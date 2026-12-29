# File Converter

A native Mac app that converts files on your Mac, without uploading them.

This version converts images: JPG, PNG, HEIC, TIFF, WebP, AVIF, GIF, BMP and camera RAW files
into JPG, PNG, HEIC, TIFF, WebP or PDF. Converted copies are saved next to the original,
which is never changed. Animated GIFs convert their first frame.

## Use it from Finder

Drag files in Finder and hold **Shift**. A wheel of formats appears at the pointer: drop the
files on one. This works while File Converter is running, and it stays in the menu bar when you
close its window. You can turn the wheel off in Settings.

## Install

Needs macOS 14 or later and Apple's developer tools (`xcode-select --install`).

```
git clone https://github.com/Som401/file-converter.git
cd file-converter
./install.sh
```

Saving as WebP needs one extra tool: `brew install webp`.

## Update

```
cd file-converter
git pull
./install.sh
```
