#include "ble_config.h"

#include <NimBLEDevice.h>

#include <mutex>
#include <string>

namespace {

const char* kServiceUuid = "5ca1d000-7b5e-4c6f-9a3d-2f1e8b6c0a11";
const char* kStatusUuid = "5ca1d001-7b5e-4c6f-9a3d-2f1e8b6c0a11";
const char* kConfigUuid = "5ca1d002-7b5e-4c6f-9a3d-2f1e8b6c0a11";
const char* kCommandUuid = "5ca1d003-7b5e-4c6f-9a3d-2f1e8b6c0a11";

NimBLEServer* server = nullptr;
NimBLECharacteristic* statusCharacteristic = nullptr;

// Les écritures arrivent dans la tâche Bluetooth ; le programme principal
// vient les chercher. Le verrou protège ces deux boîtes aux lettres.
std::mutex mailboxMutex;
std::string pendingConfig;
std::string pendingCommand;
bool hasConfig = false;
bool hasCommand = false;

class ServerCallbacks : public NimBLEServerCallbacks {
    void onDisconnect(NimBLEServer*) override {
        NimBLEDevice::startAdvertising();  // prêt pour une nouvelle connexion
    }
};

class ConfigCallbacks : public NimBLECharacteristicCallbacks {
    void onWrite(NimBLECharacteristic* characteristic) override {
        std::lock_guard<std::mutex> lock(mailboxMutex);
        pendingConfig = characteristic->getValue();
        hasConfig = true;
    }
};

class CommandCallbacks : public NimBLECharacteristicCallbacks {
    void onWrite(NimBLECharacteristic* characteristic) override {
        std::lock_guard<std::mutex> lock(mailboxMutex);
        pendingCommand = characteristic->getValue();
        hasCommand = true;
    }
};

ServerCallbacks serverCallbacks;
ConfigCallbacks configCallbacks;
CommandCallbacks commandCallbacks;

// « Skald-XXXX » : les 4 derniers caractères de l'adresse MAC.
std::string deviceName() {
    // getEfuseMac() range l'adresse à l'envers : son 5e octet est aux bits 32–39.
    uint64_t mac = ESP.getEfuseMac();
    unsigned fifthByte = (mac >> 32) & 0xFF;
    unsigned sixthByte = (mac >> 40) & 0xFF;
    char name[16];
    snprintf(name, sizeof(name), "Skald-%02X%02X", fifthByte, sixthByte);
    return name;
}

}  // namespace

void BleConfig::begin() {
    if (active_) {
        return;
    }

    NimBLEDevice::init(deviceName());
    // Lien chiffré, appairage sans code (« Just Works ») et mémorisé.
    NimBLEDevice::setSecurityAuth(true, false, true);

    server = NimBLEDevice::createServer();
    server->setCallbacks(&serverCallbacks, false);

    NimBLEService* service = server->createService(kServiceUuid);

    statusCharacteristic = service->createCharacteristic(kStatusUuid, NIMBLE_PROPERTY::READ);
    statusCharacteristic->setValue("{}");

    // Les réglages contiennent le mot de passe Wi-Fi : écriture chiffrée exigée.
    NimBLECharacteristic* config = service->createCharacteristic(
        kConfigUuid, NIMBLE_PROPERTY::WRITE | NIMBLE_PROPERTY::WRITE_ENC);
    config->setCallbacks(&configCallbacks);

    NimBLECharacteristic* command =
        service->createCharacteristic(kCommandUuid, NIMBLE_PROPERTY::WRITE);
    command->setCallbacks(&commandCallbacks);

    service->start();

    NimBLEAdvertising* advertising = NimBLEDevice::getAdvertising();
    advertising->addServiceUUID(kServiceUuid);
    advertising->setScanResponse(true);  // le nom voyage dans la réponse au scan
    advertising->start();

    active_ = true;
}

void BleConfig::end() {
    if (!active_) {
        return;
    }
    NimBLEDevice::deinit(true);
    server = nullptr;
    statusCharacteristic = nullptr;
    active_ = false;

    std::lock_guard<std::mutex> lock(mailboxMutex);
    hasConfig = false;
    hasCommand = false;
}

bool BleConfig::connected() const {
    return active_ && server != nullptr && server->getConnectedCount() > 0;
}

void BleConfig::setStatus(const String& json) {
    if (active_ && statusCharacteristic != nullptr) {
        statusCharacteristic->setValue(std::string(json.c_str()));
    }
}

bool BleConfig::takeConfig(String& json) {
    std::lock_guard<std::mutex> lock(mailboxMutex);
    if (!hasConfig) {
        return false;
    }
    json = pendingConfig.c_str();
    hasConfig = false;
    return true;
}

bool BleConfig::takeCommand(String& command) {
    std::lock_guard<std::mutex> lock(mailboxMutex);
    if (!hasCommand) {
        return false;
    }
    command = pendingCommand.c_str();
    hasCommand = false;
    return true;
}
