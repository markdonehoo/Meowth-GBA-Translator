#!/bin/bash
set -e

echo "=== Building Meowth GBA Translator (macOS) ==="

# Automatically ensure dotnet is in the PATH if installed via the official pkg installer
export PATH="$PATH:/usr/local/share/dotnet/x64:/usr/local/share/dotnet"

echo "1. Checking dependencies..."
command -v dotnet >/dev/null 2>&1 || { echo >&2 "dotnet not found. Please install .NET 8.0 SDK."; exit 1; }
command -v cmake >/dev/null 2>&1 || { echo >&2 "cmake not found. Please install cmake (brew install cmake)."; exit 1; }
python3 -c "import PyInstaller" >/dev/null 2>&1 || { echo >&2 "PyInstaller not found. Please run: pip install pyinstaller customtkinter Pillow click httpx"; exit 1; }

echo "2. Building MeowthBridge (C# Backend)..."
dotnet publish src/MeowthBridge -c Release -r osx-arm64 --self-contained true -p:PublishTrimmed=false -o src/meowth/binaries/macos
mkdir -p src/meowth/binaries/macos/resources
cp HexManiacAdvance/src/HexManiac.Core/Models/Code/*.toml src/meowth/binaries/macos/resources/
cp HexManiacAdvance/src/HexManiac.Core/Models/Code/*.txt src/meowth/binaries/macos/resources/
cp HexManiacAdvance/src/HexManiac.Core/Models/Code/*.py src/meowth/binaries/macos/resources/
chmod +x src/meowth/binaries/macos/MeowthBridge

echo "3. Building armips (C++ Assembler)..."
cd armips
mkdir -p build && cd build
cmake .. -DCMAKE_BUILD_TYPE=Release
cmake --build . --config Release
cd ../..
mkdir -p tools
cp armips/build/armips tools/armips
chmod +x tools/armips

echo "4. Pre-building glossary JSON files..."
mkdir -p resources
PYTHONPATH=src python3 -c "
from meowth.glossary import Glossary
from meowth.languages import SUPPORTED_LANGUAGES
import json
from pathlib import Path

for target in SUPPORTED_LANGUAGES:
    if target == 'en':
        continue
    # Skip regenerating Somali if it exists, otherwise it will crash looking for PokeAPI data
    if target == 'so':
        continue
    g = Glossary(source_lang='en', target_lang=target)
    data = {'source_to_target': g.source_to_target}
    out = Path('resources') / f'glossary_en_{target}.json'
    out.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
    print(f'Generated {out} ({len(g.source_to_target)} terms)')
"

echo "5. Building app with PyInstaller..."
python3 -m PyInstaller \
  --name "Meowth Translator" \
  --windowed \
  --onedir \
  --noconfirm \
  --add-data "src/meowth:meowth" \
  --add-data "resources:resources" \
  --add-data "pokeapi/data/v2/csv:pokeapi/data/v2/csv" \
  --add-data "Pokemon_GBA_Font_Patch:Pokemon_GBA_Font_Patch" \
  --add-data "tools:tools" \
  --hidden-import customtkinter \
  --hidden-import PIL \
  --hidden-import click \
  --hidden-import httpx \
  --collect-all customtkinter \
  launcher.py

echo "6. Creating DMG file..."
rm -rf dmg_content
rm -f "dist/Meowth-Translator-macOS.dmg"
mkdir -p dmg_content
cp -r "dist/Meowth Translator.app" dmg_content/
ln -s /Applications dmg_content/Applications
hdiutil create -volname "Meowth Translator" \
  -srcfolder dmg_content \
  -ov -format UDZO \
  "dist/Meowth-Translator-macOS.dmg"

echo ""
echo "=========================================================="
echo "SUCCESS! Your DMG is ready: dist/Meowth-Translator-macOS.dmg"
echo "=========================================================="
