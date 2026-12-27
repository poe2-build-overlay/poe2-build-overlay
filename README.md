# PoE 2 Build Overlay

A small always-on-top window that shows your build guide while you play Path of Exile 2: which skills and support gems to use, where to put passive points, what gear to look for, and what to do with the orbs and runes in your bag.

It is a separate window. It never touches the game. It only reads the log file the game writes on your own PC, plus the item text the game copies when you press Ctrl+C on an item.

## Download

**[Download the newest version (zip)](https://github.com/poe2-build-overlay/poe2-build-overlay/archive/refs/heads/main.zip)**

That link always gives the newest version. Share this page or that link with friends.

## Install (once)

1. Right-click the zip you downloaded, choose **Properties**, tick **Unblock** if it's there, press OK.
2. Right-click the zip again and choose **Extract All**. Put the folder somewhere it can stay, such as Documents.
3. Open the folder and double-click **Install.vbs**. It adds a desktop shortcut and starts the overlay. If Windows warns about the file, click **More info**, then **Run anyway**.
4. The first time, the overlay asks two quick questions and helps you pick a build guide.
5. In PoE 2, set **Options > Graphics > Display Mode** to **Windowed Fullscreen**, or the overlay can't show on top of the game.

**Alt+F6** hides and shows the overlay.

## Updates

You only install once. When a newer version is here, the overlay shows an **Update ready** card. Press **Update now** and it downloads, swaps itself and reopens. Your guides, ticks and settings are never touched, and **LOOK > Go back to version ...** undoes the last update.

The overlay only downloads from this page and sends nothing about you.

## Good to know

- Windows only. It uses Windows PowerShell, which is already on every Windows PC. Nothing else to install.
- Build guides come from the guide's own author. The setup suggests popular guides on [Mobalytics](https://mobalytics.gg/poe-2/builds) and reads the build file you download there, or a Path of Building code.
- This is a fan-made tool. It is not made by or connected to Grinding Gear Games or Mobalytics.
- More detail is in README.txt inside the folder.
