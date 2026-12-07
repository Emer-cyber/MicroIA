/*
 * ============================================================================
 * PROYECTO: MicroIA — Microscopio Portátil Inteligente con ESP32
 * CONTROL DUAL: Potenciómetro Físico + Control Inalámbrico BLE desde la App
 * ============================================================================
 * - Control de brillo:
 *     * Manual: Potenciómetro (GPIO 34)
 *     * Remoto: App Móvil vía BLE (soporta WRITE y WRITE_NR)
 * - Botón ON/OFF:
 *     * Manual: Pulsador en GPIO 14 (INPUT_PULLUP)
 *     * Remoto: Switch en la App Móvil vía BLE
 * - Salida PWM LED: GPIO 18 a 5 kHz (libre de parpadeo para cámaras de celular)
 * - Telemetría: Monitor Serie a 115200 baudios
 * ============================================================================
 */

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

// --- ASIGNACIÓN DE PINES HARDWARE ---
const int PIN_POT   = 34; // Pin central del potenciómetro (Entrada analógica ADC1)
const int PIN_LED   = 18; // Salida PWM hacia el ánodo del LED
const int PIN_BOTON = 14; // Botón físico ON/OFF opcional (con Pull-Up interno)

// --- CONFIGURACIÓN PWM ---
const int CANAL_PWM       = 0;
const int FRECUENCIA_PWM  = 5000; // 5 kHz (flicker-free para cámaras de celular)
const int RESOLUCION_PWM  = 8;    // 8 bits (0 a 255)

// --- IDENTIFICADORES BLE (UUIDs estándar para MicroIA) ---
#define NOMBRE_DISPOSITIVO     "MicroIA-Microscopio"
#define SERVICE_UUID           "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CHAR_POWER_UUID        "1c95d5e3-d8f7-413a-bf3d-7a2e5d7be87e" // ON/OFF
#define CHAR_BRIGHTNESS_UUID   "beb5483e-36e1-4688-b7f5-ea07361b26a8" // 0 a 100%

// --- VARIABLES DE ESTADO ---
bool sistemaEncendido = true;       // Estado del LED (true = encendido, false = apagado)
int brilloPorcentaje  = 50;         // Brillo actual (0 a 100%)
int ultimoValorPot    = 50;         // Para detectar giro físico del potenciómetro
bool dispositivoConectado = false;  // Estado de la conexión BLE
unsigned long tiempoUltimoComandoBLE = 0; // Evita que el ruido del potenciómetro pise a la app

// Antirrebote para el botón físico
int ultimoEstadoBoton = HIGH;
unsigned long ultimoTiempoRebote = 0;
const unsigned long RETARDO_REBOTE = 200; // 200 ms

// Temporizador para telemetría serial
unsigned long ultimoTiempoTelemetria = 0;

// Punteros a características BLE
BLEServer* pServer = nullptr;
BLECharacteristic* pCharPower = nullptr;
BLECharacteristic* pCharBrightness = nullptr;

// --- FUNCIÓN PARA APLICAR PWM AL LED ---
void actualizarLuzLED() {
  int valorPWM = 0;

  if (sistemaEncendido && brilloPorcentaje > 0) {
    // Mapeo suave de 1-100% a PWM 5-255
    valorPWM = map(brilloPorcentaje, 1, 100, 5, 255);
    valorPWM = constrain(valorPWM, 0, 255);
  } else {
    valorPWM = 0;
  }

  #if defined(ESP_ARDUINO_VERSION) && ESP_ARDUINO_VERSION >= ESP_ARDUINO_VERSION_VAL(3, 0, 0)
    analogWrite(PIN_LED, valorPWM);
  #else
    ledcWrite(CANAL_PWM, valorPWM);
  #endif
}

// --- CALLBACKS DE CONEXIÓN BLE ---
class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer* pServer) {
    dispositivoConectado = true;
    Serial.println("\n[BLE] ¡Celular CONECTADO a MicroIA!");
  }

  void onDisconnect(BLEServer* pServer) {
    dispositivoConectado = false;
    Serial.println("\n[BLE] Celular DESCONECTADO. Reiniciando publicidad BLE...");
    pServer->startAdvertising();
  }
};

// --- CALLBACK PARA RECIBIR COMANDOS DE ENCENDIDO/APAGADO ---
class PowerCharCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* pCharacteristic) {
    uint8_t* pData = pCharacteristic->getData();
    size_t len = pCharacteristic->getLength();
    if (len > 0) {
      if (pData[0] == 1 || pData[0] == '1') {
        sistemaEncendido = true;
      } else if (pData[0] == 0 || pData[0] == '0') {
        sistemaEncendido = false;
      }
      tiempoUltimoComandoBLE = millis();
      actualizarLuzLED();
      Serial.print("[BLE Remoto] Estado LED: ");
      Serial.println(sistemaEncendido ? "ENCENDIDO" : "APAGADO");
    }
  }
};

// --- CALLBACK PARA RECIBIR EL NIVEL DE BRILLO (0 a 100%) ---
class BrightnessCharCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* pCharacteristic) {
    uint8_t* pData = pCharacteristic->getData();
    size_t len = pCharacteristic->getLength();
    if (len > 0) {
      int nuevoBrillo = 0;
      if (len == 1) {
        nuevoBrillo = (int)pData[0];
      } else {
        String s = pCharacteristic->getValue();
        nuevoBrillo = s.toInt();
      }

      brilloPorcentaje = constrain(nuevoBrillo, 0, 100);
      ultimoValorPot = brilloPorcentaje; // Sincronizar referencia para evitar carrera con ADC
      tiempoUltimoComandoBLE = millis(); // Bloquear sobreescritura del potenciómetro por 1.5s

      if (brilloPorcentaje > 0 && !sistemaEncendido) {
        sistemaEncendido = true;
      }
      actualizarLuzLED();

      Serial.print("[BLE Remoto] Brillo recibido de la App: ");
      Serial.print(brilloPorcentaje);
      Serial.println("%");
    }
  }
};

void setup() {
  Serial.begin(115200);
  delay(200);
  Serial.println("\n=======================================================");
  Serial.println("   MicroIA - Microscopio ESP32 con Soporte BLE Activo   ");
  Serial.println("=======================================================");

  // 1. Configurar botón físico con Pull-Up
  pinMode(PIN_BOTON, INPUT_PULLUP);

  // 2. Configurar salida PWM para el LED
  #if defined(ESP_ARDUINO_VERSION) && ESP_ARDUINO_VERSION >= ESP_ARDUINO_VERSION_VAL(3, 0, 0)
    pinMode(PIN_LED, OUTPUT);
    analogWrite(PIN_LED, 0);
  #else
    ledcSetup(CANAL_PWM, FRECUENCIA_PWM, RESOLUCION_PWM);
    ledcAttachPin(PIN_LED, CANAL_PWM);
    ledcWrite(CANAL_PWM, 0);
  #endif

  // 3. Inicializar Servidor BLE
  BLEDevice::init(NOMBRE_DISPOSITIVO);
  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  // Crear servicio principal
  BLEService* pService = pServer->createService(SERVICE_UUID);

  // Característica Power (ON/OFF)
  pCharPower = pService->createCharacteristic(
    CHAR_POWER_UUID,
    BLECharacteristic::PROPERTY_READ |
    BLECharacteristic::PROPERTY_WRITE |
    BLECharacteristic::PROPERTY_WRITE_NR |
    BLECharacteristic::PROPERTY_NOTIFY
  );
  pCharPower->setCallbacks(new PowerCharCallbacks());
  pCharPower->addDescriptor(new BLE2902());
  uint8_t initPower = sistemaEncendido ? 1 : 0;
  pCharPower->setValue(&initPower, 1);

  // Característica Brightness (0 - 100%) con soporte de WRITE y WRITE_NR
  pCharBrightness = pService->createCharacteristic(
    CHAR_BRIGHTNESS_UUID,
    BLECharacteristic::PROPERTY_READ |
    BLECharacteristic::PROPERTY_WRITE |
    BLECharacteristic::PROPERTY_WRITE_NR |
    BLECharacteristic::PROPERTY_NOTIFY
  );
  pCharBrightness->setCallbacks(new BrightnessCharCallbacks());
  pCharBrightness->addDescriptor(new BLE2902());
  uint8_t initBright = (uint8_t)brilloPorcentaje;
  pCharBrightness->setValue(&initBright, 1);

  // Iniciar servicio y publicidad
  pService->start();
  BLEAdvertising* pAdvertising = BLEDevice::getAdvertising();
  pAdvertising->addServiceUUID(SERVICE_UUID);
  pAdvertising->setScanResponse(true);
  pAdvertising->setMinPreferred(0x06);
  pAdvertising->setMinPreferred(0x12);
  BLEDevice::startAdvertising();

  Serial.println("[BLE] Anunciando como: MicroIA-Microscopio");
  Serial.println("[BLE] Listo para recibir comandos de la App...");

  // Inicializar estado de luz
  actualizarLuzLED();
}

void loop() {
  // 1. GESTIÓN DEL BOTÓN FÍSICO (PIN 14) CON ANTIRREBOTE
  int lecturaBoton = digitalRead(PIN_BOTON);
  if (lecturaBoton == LOW && ultimoEstadoBoton == HIGH) {
    if ((millis() - ultimoTiempoRebote) > RETARDO_REBOTE) {
      sistemaEncendido = !sistemaEncendido;
      ultimoTiempoRebote = millis();
      actualizarLuzLED();

      Serial.print(">>> [BOTÓN FÍSICO]: ");
      Serial.println(sistemaEncendido ? "ENCENDIDO" : "APAGADO");

      // Notificar a la app vía BLE
      if (dispositivoConectado && pCharPower != nullptr) {
        uint8_t estado = sistemaEncendido ? 1 : 0;
        pCharPower->setValue(&estado, 1);
        pCharPower->notify();
      }
    }
  }
  ultimoEstadoBoton = lecturaBoton;

  // 2. GESTIÓN DEL POTENCIÓMETRO FÍSICO (PIN 34)
  // Si la app envió un comando recientemente, pausar 1.5 s para evitar que el ruido del ADC pise la app
  if (millis() - tiempoUltimoComandoBLE > 1500) {
    int lecturaADC = analogRead(PIN_POT);
    int nuevoPorcentaje = 0;

    if (lecturaADC > 40) {
      nuevoPorcentaje = map(lecturaADC, 40, 4095, 1, 100);
      nuevoPorcentaje = constrain(nuevoPorcentaje, 1, 100);
    } else {
      nuevoPorcentaje = 0;
    }

    // Detectar giro intencional físico (cambio real de al menos 5%)
    if (abs(nuevoPorcentaje - ultimoValorPot) >= 5) {
      ultimoValorPot = nuevoPorcentaje;
      brilloPorcentaje = nuevoPorcentaje;

      if (brilloPorcentaje > 0 && !sistemaEncendido) {
        sistemaEncendido = true;
      }
      actualizarLuzLED();

      // Notificar a la app móvil para mover el slider en la pantalla
      if (dispositivoConectado && pCharBrightness != nullptr) {
        uint8_t val = (uint8_t)brilloPorcentaje;
        pCharBrightness->setValue(&val, 1);
        pCharBrightness->notify();
      }
    }
  }

  // 3. TELEMETRÍA SERIE EN VIVO (Cada 350 ms)
  if (millis() - ultimoTiempoTelemetria >= 350) {
    ultimoTiempoTelemetria = millis();

    Serial.print("POT ADC: ");
    Serial.print(analogRead(PIN_POT));
    Serial.print(" | Brillo: ");
    Serial.print(brilloPorcentaje);
    Serial.print("% | LED: ");
    Serial.print(sistemaEncendido ? "ON" : "OFF");
    Serial.print(" | BLE: ");
    Serial.println(dispositivoConectado ? "CONECTADO" : "ANUNCIANDO");
  }

  delay(20);
}
