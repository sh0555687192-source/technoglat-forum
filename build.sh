#!/bin/bash
# Rebuild the Techno-Glatt forum APK on Linux.
# Requires: JDK 17+, Android SDK (platforms;android-34, build-tools;34.0.0), python3 + Pillow.
set -e
: "${ANDROID_HOME:?set ANDROID_HOME to your SDK}"
BT=$ANDROID_HOME/build-tools/34.0.0
ANDROID_JAR=$ANDROID_HOME/platforms/android-34/android.jar
OUT="$PWD/out"
rm -rf "$OUT" && mkdir -p "$OUT/gen" "$OUT/classes" "$OUT/dex" assets

# 1. Decode the forum's logo and generate launcher icons from it
base64 -d icon-source.png.b64 > icon-source.png
python3 - <<'PYEOF'
from PIL import Image, ImageDraw
import os
logo = Image.open('icon-source.png').convert('RGBA')
def on_white(size, scale=0.82):
    bg = Image.new('RGBA', (size, size), (255,255,255,255))
    ls = int(size*scale)
    l = logo.resize((ls, ls), Image.Resampling.LANCZOS)
    off = (size-ls)//2
    bg.paste(l, (off, off), l)
    return bg
dens = {'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}
for d,s in dens.items():
    os.makedirs(f'res/mipmap-{d}', exist_ok=True)
    ic = on_white(s)
    ic.save(f'res/mipmap-{d}/ic_launcher.png')
    mask = Image.new('L', (s,s), 0)
    ImageDraw.Draw(mask).ellipse([0,0,s-1,s-1], fill=255)
    rnd = Image.new('RGBA', (s,s), (0,0,0,0))
    rnd.paste(ic, (0,0), mask)
    rnd.save(f'res/mipmap-{d}/ic_launcher_round.png')
fdens = {'mdpi':108,'hdpi':162,'xhdpi':216,'xxhdpi':324,'xxxhdpi':432}
for d,s in fdens.items():
    fg = Image.new('RGBA', (s,s), (0,0,0,0))
    ls = int(s*0.62)
    l = logo.resize((ls,ls), Image.LANCZOS)
    off=(s-ls)//2
    fg.paste(l,(off,off),l)
    fg.save(f'res/mipmap-{d}/ic_launcher_foreground.png')
logo.save('res/drawable/ic_splash_logo.png')
print('icons generated')
PYEOF

# 2. Compile resources and link the APK
$BT/aapt2 compile --dir res -o $OUT/res.zip
$BT/aapt2 link -o $OUT/app-unsigned.apk -I $ANDROID_JAR --manifest AndroidManifest.xml \
  --java $OUT/gen -A assets --min-sdk-version 24 --target-sdk-version 34 $OUT/res.zip

# 3. Compile Java and dex
find $OUT/gen -name '*.java' > $OUT/sources.txt
echo src/com/technoglat/app/MainActivity.java >> $OUT/sources.txt
javac -encoding UTF-8 -source 8 -target 8 -classpath $ANDROID_JAR -d $OUT/classes @$OUT/sources.txt
$BT/d8 --lib $ANDROID_JAR --min-api 24 --output $OUT/dex $(find $OUT/classes -name '*.class')
(cd "$OUT/dex" && zip -q "$OUT/app-unsigned.apk" classes.dex)
$BT/zipalign -f 4 $OUT/app-unsigned.apk $OUT/app-aligned.apk

# 4. Sign (create a keystore first with: keytool -genkeypair -keystore tg.keystore -alias tgkey -keyalg RSA)
$BT/apksigner sign --ks tg.keystore --ks-pass pass:android --key-pass pass:android --ks-key-alias tgkey --out "$OUT/technoglat-v1.apk" "$OUT/app-aligned.apk"
$BT/apksigner verify "$OUT/technoglat-v1.apk"
echo "built: $OUT/technoglat-v1.apk"
