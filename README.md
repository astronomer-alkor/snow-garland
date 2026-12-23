# Snow Garland

Snow for your Mac desktop. It falls over everything, settles on top of your windows and stays there: drag a window and the drift rides along with it, close the window and the snow falls down.

![Snow on a window, Santa above a snowman, the snowplow and the New Year fireworks](preview.jpg)

## What it does

- **New Year.** On December 31 the menu bar counts down the time left. At midnight there are fireworks over the whole screen for a minute, with the number of the new year written in sparks. You can also launch them from the menu at any time.
- **Snowmen.** Hold ⌥ and move the cursor along a drift to roll a ball. Put three on top of each other and the snowman gets a hat, a scarf, buttons and twig arms.
- **Lights and icicles** on every window and under the menu bar. The lights twinkle or run one after another.
- **A snowplow** clears the bottom of the screen every 5 minutes. You can also call it from the menu.
- **Santa** flies by every 10 to 20 minutes.
- **Frost** grows in the corners of the screen when the mouse has been idle for 25 seconds, and thaws when you move it.
- **Stars and northern lights** behind your windows, at night or always.

Everything can be turned off in the menu bar (the snowflake icon). The menu is in English or Russian, depending on the system language.

## Install

There is no ready-made download: you build the app on your own Mac, which takes about a minute. You need macOS 13 or later.

1. Install Apple's Command Line Tools, unless you already have them or Xcode:

   ```sh
   xcode-select --install
   ```

2. Download and build:

   ```sh
   git clone https://github.com/astronomer-alkor/snow-garland
   cd snow-garland
   ./build.sh
   ```

3. Move the app to Applications and open it:

   ```sh
   mv build/SnowGarland.app /Applications/
   open /Applications/SnowGarland.app
   ```

A snowflake appears in the menu bar, and it starts to snow. To start the app with your Mac, turn on "Launch at login" in its menu. To remove it, choose "Quit" and delete the app from Applications.

## How it works

It is about 2,900 lines of Swift with SpriteKit and no other dependencies. All the pictures are drawn in code.

A transparent window that ignores clicks covers each screen. The app asks macOS for the list of windows (`CGWindowListCopyWindowInfo`) and uses their position, size and order, and the name of the app each one belongs to (to skip system panels). It does not read window titles or contents, does not need the Screen Recording permission and does not go online. The Accessibility permission is optional and only helps to find the exact edge of the Dock.

It draws 30 frames a second, and 60 while you drag a window or during fireworks. In Low Power Mode there is less snow, and over full-screen apps it pauses.

The first version was written by Claude Opus 5.5 from a single prompt in 8 minutes. Most of the other features came from about twenty follow-up messages.

## Inspiration

Snow that settles on windows goes back to Rick Jansen's [Xsnow](https://en.wikipedia.org/wiki/Xsnow) from 1984. This project uses none of its code or artwork.

## License

[MIT](LICENSE)
