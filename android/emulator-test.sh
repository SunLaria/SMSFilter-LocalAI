#!/usr/bin/env bash
# בדיקה באמולטור: עדכון מודל מההתחלה ועד הסוף, והתראה על הודעת ספאם
set -e
APP=com.hebsmsfilter.app

screen() { adb exec-out screencap -p > "$1.png"; }
ui() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null; adb shell cat /sdcard/ui.xml; }
tap_button() { adb shell input tap 540 1092; }
start() { adb shell am force-stop $APP; adb shell am start -W -n $APP/.MainActivity; }
wait_for() {  # אם אין עדיין רשת, לחיצה על הכפתור בודקת שוב
  for _ in 1 2 3 4 5 6 7 8; do
    sleep 8
    if ui | grep -q "$1"; then return 0; fi
    if ui | grep -q "אין חיבור"; then tap_button; fi
  done
  screen failed
  return 1
}

adb install -g android/app/build/outputs/apk/debug/app-debug.apk

# מודל "ישן": אותו מודל עם סף אחר (מספר ממשי בהיסט 8)
python3 -c "import struct;b=bytearray(open('ios/Shared/model.bin','rb').read());b[8:12]=struct.pack('<f',0.91);open('old.bin','wb').write(b)"
adb push old.bin /data/local/tmp/old.bin
adb shell run-as $APP mkdir -p files
adb shell run-as $APP cp /data/local/tmp/old.bin files/model.bin

start
wait_for "יש עדכון חדש"
screen android-update
tap_button
wait_for "עדכון אחרון"
screen android
test "$(adb exec-out run-as $APP cat files/model.bin | sha256sum | cut -c1-64)" = "$(sha256sum ios/Shared/model.bin | cut -c1-64)"

adb emu sms send 5550001 "אמא אני בדרך הביתה"
sleep 8
test $(adb shell dumpsys notification --noredact | grep -c "channel=spam") -eq 0
adb emu sms send 5550002 "מבצע רק היום! 70% הנחה על הכל. להסרה השב הסר https://shop.example.com"
sleep 10
adb shell dumpsys notification --noredact | grep -q "channel=spam"
adb shell cmd statusbar expand-notifications
sleep 3
screen android-alert
