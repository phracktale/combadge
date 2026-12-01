#include "settings.h"

#include <ArduinoJson.h>
#include <Preferences.h>
#include <WiFi.h>
#include <esp_random.h>

namespace {

const char* kNamespace = "skald";

}  // namespace

void Settings::begin() {
    Preferences prefs;
    prefs.begin(kNamespace, false);

    link_.ssid = prefs.getString("ssid", "");
    link_.pass = prefs.getString("pass", "");
    link_.url = prefs.getString("url", "");
    link_.token = prefs.getString("token", "");

    bool hasKey = prefs.getBytes("key", key_, sizeof(key_)) == sizeof(key_);
    if (!hasKey) {
        // Le générateur aléatoire de l'ESP32 n'est fiable que radio allumée.
        WiFi.mode(WIFI_STA);
        esp_fill_random(key_, sizeof(key_));
        installId_ = esp_random();
        WiFi.mode(WIFI_OFF);

        prefs.putBytes("key", key_, sizeof(key_));
        prefs.putUInt("install", installId_);
    } else {
        installId_ = prefs.getUInt("install", 0);
    }

    prefs.end();
}

bool Settings::provisioned() const {
    return link_.ssid.length() > 0 && link_.url.length() > 0 && link_.token.length() > 0;
}

bool Settings::saveLinkFromJson(const String& json) {
    JsonDocument doc;
    if (deserializeJson(doc, json) != DeserializationError::Ok) {
        return false;
    }

    LinkSettings link;
    link.ssid = doc["ssid"] | "";
    link.pass = doc["pass"] | "";
    link.url = doc["url"] | "";
    link.token = doc["token"] | "";

    while (link.url.endsWith("/")) {
        link.url.remove(link.url.length() - 1);
    }
    bool urlOk = link.url.startsWith("http://") || link.url.startsWith("https://");
    if (link.ssid.length() == 0 || link.token.length() == 0 || !urlOk) {
        return false;
    }

    link_ = link;
    Preferences prefs;
    prefs.begin(kNamespace, false);
    prefs.putString("ssid", link_.ssid);
    prefs.putString("pass", link_.pass);
    prefs.putString("url", link_.url);
    prefs.putString("token", link_.token);
    prefs.end();
    return true;
}

void Settings::clearLink() {
    link_ = LinkSettings();
    Preferences prefs;
    prefs.begin(kNamespace, false);
    prefs.remove("ssid");
    prefs.remove("pass");
    prefs.remove("url");
    prefs.remove("token");
    prefs.end();
}

uint32_t Settings::nextSequence() {
    Preferences prefs;
    prefs.begin(kNamespace, false);
    uint32_t sequence = prefs.getUInt("seq", 0) + 1;
    prefs.putUInt("seq", sequence);
    prefs.end();
    return sequence;
}
