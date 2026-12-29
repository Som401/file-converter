# Sanguine

A native Mac app that converts files on your Mac, without uploading them.

**Images:** JPG, PNG, HEIC, TIFF, WebP, AVIF, GIF, BMP and camera RAW files
into JPG, PNG, WebP, HEIC, TIFF, AVIF, BMP or PDF. 

**Video:** MP4, MOV, MKV, WebM, AVI, WMV and more into MP4, MOV, WebM, MKV, GIF, or MP3 for the sound.

**Audio:** MP3, M4A, WAV, FLAC, OGG, Opus, AIFF, WMA and more into MP3, M4A, WAV, FLAC, OGG, Opus or AIFF.

**PDF:** merge several, split into pages or ranges such as `1-3, 5`, or convert to JPG, PNG or text.

**Office:** Word, Excel, PowerPoint and OpenDocument files to PDF and between formats. This needs LibreOffice:
`brew install --cask libreoffice`.

Converted copies are saved next to the original,
which is never changed. Animated GIFs convert their first frame.

## Use it from Finder

Drag files in Finder or on the desktop and hold **Shift**. A wheel of formats appears at the pointer: drop the
files on one. This works while Sanguine is running, and it stays in the menu bar when you
close its window. You can turn the wheel off in Settings.

Without dragging: point at a file in Finder or on the desktop, press **⌃⌥C** (Control, Option, C) and click a
format. The first time, macOS asks you to allow Sanguine under System Settings, Privacy &
Security, Accessibility, which lets it see which file is under the pointer. macOS asks again
after each update.

## Install

Needs macOS 14 or later and Apple's developer tools (`xcode-select --install`).

```
git clone https://github.com/Som401/file-converter.git
cd file-converter
./install.sh
```

WebP, AVIF, video and audio need extra tools: `brew install webp libavif ffmpeg`.

## Update

```
cd file-converter
git pull
./install.sh
```
