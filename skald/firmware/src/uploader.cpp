#include "uploader.h"

#include <ArduinoJson.h>
#include <SD.h>
#include <WiFi.h>
#include <sys/time.h>

#include <algorithm>
#include <vector>

#include "config.h"
#include "pcm_cipher.h"
#include "rec_format.h"
#include "root_ca.h"

namespace {

const char* kRecDir = "/rec";
const size_t kChunkSizeLarge = 256 * 1024;  // avec la mémoire PSRAM du XIAO
const size_t kChunkSizeSmall = 32 * 1024;   // sinon
const uint32_t kWifiTimeoutMs = 15000;
const int kMaxAttempts = 3;

bool isRecording(const String& name) {
    return name.endsWith(".skr");
}

// Chemins des enregistrements présents sur la carte, du plus ancien au plus récent.
std::vector<String> listRecordings() {
    std::vector<String> paths;
    File dir = SD.open(kRecDir);
    if (!dir) {
        return paths;
    }
    for (File entry = dir.openNextFile(); entry; entry = dir.openNextFile()) {
        String name = entry.name();
        if (!entry.isDirectory() && isRecording(name)) {
            paths.push_back(String(kRecDir) + "/" + name.substring(name.lastIndexOf('/') + 1));
        }
        entry.close();
    }
    dir.close();
    std::sort(paths.begin(), paths.end(), [](const String& a, const String& b) { return a < b; });
    return paths;
}

}  // namespace

const char* linkStatusName(LinkStatus status) {
    switch (status) {
        case LinkStatus::Testing:    return "testing";
        case LinkStatus::Ok:         return "ok";
        case LinkStatus::WifiFail:   return "wifi_fail";
        case LinkStatus::ServerFail: return "server_fail";
        case LinkStatus::AuthFail:   return "auth_fail";
        default:                     return "unknown";
    }
}

void Uploader::begin(Settings* settings) {
    settings_ = settings;
    secureClient_.setCACert(kRootCaPem);
    http_.setReuse(true);  // une seule connexion pour tous les morceaux

    chunkSize_ = kChunkSizeLarge;
    chunk_ = static_cast<uint8_t*>(ps_malloc(chunkSize_));
    if (chunk_ == nullptr) {
        chunkSize_ = kChunkSizeSmall;
        chunk_ = static_cast<uint8_t*>(malloc(chunkSize_));
    }
}

int Uploader::countPending() {
    return static_cast<int>(listRecordings().size());
}

void Uploader::startSync(uint8_t batteryPercent) {
    start(false, batteryPercent);
}

void Uploader::startTest(uint8_t batteryPercent) {
    start(true, batteryPercent);
}

void Uploader::start(bool testOnly, uint8_t batteryPercent) {
    abort();
    testOnly_ = testOnly;
    batteryPercent_ = batteryPercent;
    abortRequested_ = false;
    finished_ = false;
    running_ = true;
    linkStatus_ = LinkStatus::Testing;
    // La poignée de main TLS demande une pile confortable.
    xTaskCreate(taskEntry, "uploader", 16384, this, 3, nullptr);
}

void Uploader::abort() {
    if (!running_) {
        finished_ = false;
        return;
    }
    abortRequested_ = true;
    WiFi.disconnect();  // fait échouer tout de suite une requête en cours
    while (running_) {
        delay(10);
    }
    finished_ = false;  // un travail interrompu n'a pas de résultat à signaler
}

bool Uploader::takeFinished(bool& success) {
    if (!finished_) {
        return false;
    }
    finished_ = false;
    success = success_;
    return true;
}

void Uploader::taskEntry(void* self) {
    Uploader* uploader = static_cast<Uploader*>(self);
    uploader->success_ = uploader->work();

    uploader->http_.end();
    WiFi.disconnect(true);
    WiFi.mode(WIFI_OFF);

    uploader->finished_ = true;
    uploader->running_ = false;
    vTaskDelete(nullptr);
}

bool Uploader::work() {
    if (chunk_ == nullptr || !settings_->provisioned()) {
        linkStatus_ = LinkStatus::Unknown;
        return false;
    }
    if (!connectWifi()) {
        linkStatus_ = LinkStatus::WifiFail;
        return false;
    }
    if (!ping()) {
        return false;  // ping() a renseigné linkStatus_
    }
    linkStatus_ = LinkStatus::Ok;
    return testOnly_ ? true : uploadAll();
}

bool Uploader::connectWifi() {
    const LinkSettings& link = settings_->link();
    WiFi.mode(WIFI_STA);
    WiFi.begin(link.ssid.c_str(), link.pass.c_str());

    uint32_t startMs = millis();
    while (WiFi.status() != WL_CONNECTED) {
        if (abortRequested_ || millis() - startMs > kWifiTimeoutMs) {
            return false;
        }
        delay(100);
    }
    return true;
}

// Vérifie le jeton et règle l'horloge de l'insigne sur celle du serveur.
bool Uploader::ping() {
    String path = "/api/device/ping?battery=" + String(batteryPercent_) + "&fw=" SKALD_FIRMWARE_VERSION;
    String response;
    int code = request("GET", path, nullptr, nullptr, 0, response);

    if (code == 401) {
        linkStatus_ = LinkStatus::AuthFail;
        return false;
    }
    JsonDocument doc;
    if (code != 200 || deserializeJson(doc, response) != DeserializationError::Ok) {
        linkStatus_ = LinkStatus::ServerFail;
        return false;
    }

    uint32_t serverTime = doc["time"] | 0;
    if (serverTime > 0) {
        timeval now = {};
        now.tv_sec = serverTime;
        settimeofday(&now, nullptr);
    }
    return true;
}

bool Uploader::uploadAll() {
    for (const String& path : listRecordings()) {
        if (abortRequested_ || !uploadFile(path)) {
            return false;
        }
    }
    return true;
}

// Envoie un enregistrement morceau par morceau, puis le supprime de la carte
// une fois que le serveur a confirmé l'avoir en entier.
bool Uploader::uploadFile(const String& path) {
    // « file » se ferme tout seul en fin de fonction ; close() n'est appelé
    // explicitement que là où il faut fermer avant de supprimer ou renommer.
    File file = SD.open(path, FILE_READ);
    if (!file) {
        return false;
    }

    uint8_t headerBytes[skald::kRecHeaderSize];
    skald::RecHeader header;
    bool headerOk = file.read(headerBytes, sizeof(headerBytes)) == sizeof(headerBytes) &&
                    skald::decodeRecHeader(headerBytes, header);
    if (!headerOk) {
        // Fichier inconnu ou abîmé : on le met de côté pour ne pas bloquer la file.
        file.close();
        SD.rename(path, path + ".bad");
        return true;
    }

    // Taille des données audio, arrondie à un nombre entier d'échantillons.
    uint32_t pcmSize = (file.size() - skald::kRecHeaderSize) & ~1u;
    if (pcmSize == 0) {
        file.close();
        SD.remove(path);
        return true;
    }

    // Identifiant côté serveur : <installation>-<numéro>, ex. a1b2c3d4-000042.
    String fileName = path.substring(path.lastIndexOf('/') + 1);
    String sequence = fileName.substring(0, fileName.length() - 4);
    char installId[9];
    snprintf(installId, sizeof(installId), "%08x", static_cast<unsigned>(settings_->installId()));
    String basePath = String("/api/device/recordings/") + installId + "-" + sequence;

    PcmCipher cipher;
    uint32_t offset = 0;
    int failures = 0;

    while (offset < pcmSize) {
        if (abortRequested_) {
            return false;
        }

        size_t length = std::min<size_t>(chunkSize_, pcmSize - offset);
        file.seek(skald::kRecHeaderSize + offset);
        if (file.read(chunk_, length) != length) {
            return false;
        }
        if (header.encrypted) {
            cipher.begin(settings_->key(), header.nonce, offset);
            cipher.process(chunk_, length);
        }

        String response;
        int code = request("PUT", basePath + "/chunk?offset=" + String(offset),
                           "application/octet-stream", chunk_, length, response);

        JsonDocument doc;
        bool understood = (code == 200 || code == 409) &&
                          deserializeJson(doc, response) == DeserializationError::Ok;
        if (!understood) {
            bool tokenRejected = code == 401;
            if (tokenRejected) {
                linkStatus_ = LinkStatus::AuthFail;
            }
            failures++;
            if (tokenRejected || failures >= kMaxAttempts) {
                return false;
            }
            delay(1000);
            continue;
        }

        // Le serveur indique ce qu'il possède : on reprend toujours de là.
        uint32_t serverSize = doc["size"] | 0;
        bool alreadyComplete = doc["complete"] | false;
        if (alreadyComplete) {
            break;
        }
        bool progressed = code == 409 || serverSize > offset;
        if (serverSize > pcmSize || !progressed) {
            return false;  // incohérence : on réessaiera à la prochaine synchronisation
        }
        offset = serverSize;
        failures = 0;
    }

    // Finalisation.
    JsonDocument body;
    body["size"] = pcmSize;
    body["sample_rate"] = header.sampleRate;
    if (header.startedAtEpoch > 0) {
        body["started_at"] = header.startedAtEpoch;
    } else {
        body["started_at"] = nullptr;
    }
    String json;
    serializeJson(body, json);

    String response;
    int code = request("POST", basePath + "/complete", "application/json",
                       reinterpret_cast<uint8_t*>(json.begin()), json.length(), response);
    file.close();
    if (code != 200 && code != 201) {
        return false;
    }

    // Le serveur a tout : on peut libérer la carte.
    SD.remove(path);
    return true;
}

// Envoie une requête au backend. Renvoie le code HTTP (négatif si la
// connexion a échoué) et remplit response avec le corps de la réponse.
int Uploader::request(const char* method, const String& path, const char* contentType,
                      uint8_t* body, size_t length, String& response) {
    const LinkSettings& link = settings_->link();
    String url = link.url + path;

    bool started = url.startsWith("https://") ? http_.begin(secureClient_, url)
                                              : http_.begin(plainClient_, url);
    if (!started) {
        return -1;
    }
    http_.setConnectTimeout(8000);
    http_.setTimeout(15000);
    http_.addHeader("Authorization", "Bearer " + link.token);
    if (contentType != nullptr) {
        http_.addHeader("Content-Type", contentType);
    }

    int code = http_.sendRequest(method, body, length);
    if (code > 0) {
        response = http_.getString();
    }
    http_.end();
    return code;
}
