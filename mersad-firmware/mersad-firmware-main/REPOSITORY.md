# Standalone firmware setup

```sh
git clone https://github.com/MohamedKasabgy/mersad-firmware.git
cd mersad-firmware
```

Install Arduino CLI, then the direct versions used by the supplied release:

```sh
arduino-cli core update-index --additional-urls https://espressif.github.io/arduino-esp32/package_esp32_index.json
arduino-cli core install esp32:esp32@3.3.12 --additional-urls https://espressif.github.io/arduino-esp32/package_esp32_index.json
arduino-cli lib update-index
arduino-cli lib install "NimBLE-Arduino@2.6.0" "SparkFun u-blox GNSS Arduino Library@2.2.29" "Adafruit BNO08x@1.2.7"
mkdir -p build
arduino-cli compile --fqbn esp32:esp32:esp32 --build-path build MersadDevice
```

The library installer also resolves required Adafruit dependencies. Installation/compiler/transitive versions can affect rebuilt binary hashes; the delivered source and application hashes remain recorded in `release/build-manifest.json`. See the README for deliberate upload commands and board wiring. No sibling repository, private `work/arduino-cli.yaml`, Wi-Fi credentials or factory flash dump is required to compile this sketch.

Two host-only C++ tests need Clang++ with C++17 and AddressSanitizer/UBSan, no ESP32 or Arduino installation:

```sh
mkdir -p build
clang++ -std=c++17 -fsanitize=address,undefined tests/clock_protocol_test.cpp -o build/clock-protocol-test
build/clock-protocol-test
clang++ -std=c++17 -fsanitize=address,undefined tests/motion_window_test.cpp -o build/motion-window-test
build/motion-window-test
```

Both commands were actually rerun from the separated firmware tree and passed. No ESP32 compile, flash, sensor test or new radio test was performed during this documentation/repository split. The recorded release bench evidence is historical and keeps its original limitations.

The phone in [mersad-app](https://github.com/MohamedKasabgy/mersad-app) owns BLE and internet transfer. [mersad-backend](https://github.com/MohamedKasabgy/mersad-backend) stores authenticated trips; it is not needed for these host tests. Mechanical parts and the compact soldered harness are in [mersad-enclosure](https://github.com/MohamedKasabgy/mersad-enclosure).

Official installation syntax: [Arduino core install](https://arduino.github.io/arduino-cli/1.6/commands/arduino-cli_core_install/), [Arduino library install](https://arduino.github.io/arduino-cli/1.6/commands/arduino-cli_lib_install/), [Espressif stable package index](https://docs.espressif.com/projects/arduino-esp32/en/latest/installing.html).

ملخص: استنسخ المستودع ثم ثبّت الإصدارات المذكورة. الاختباران المكتبيان نجحا دون استخدامESP32؛ البناء والرفع موثقان، ولم يُعد الرفع على الجهاز أثناء فصل المستودعات.
