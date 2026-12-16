# AirSwitch

Move Bluetooth headphones between a Mac and an iPhone with one tap on the iPhone.

Apple's Automatic Switching does not work with most third-party headphones. Many of them hold a
single connection and ignore every other device while they are in use. AirSwitch works around that:
the side that has the headphones lets go, then the other side connects.

There is no iPhone app to install and the two devices do not need to share a network. The iPhone side
is two shortcuts, and they reach the Mac through Universal Clipboard.

## What it does

- **To Mac**: a shortcut that moves the headphones from the iPhone to the Mac.
- **To iPhone**: a shortcut that moves them back.
- **Connect when this Mac plays audio** (optional, off by default): if the headphones are free, the Mac
  connects to them when an app plays audio for more than a second. It cannot take them while the
  iPhone is using them; use **To Mac** for that. Turn it on in the menu.

A switch takes roughly 10 to 20 seconds. It is not instant like Apple's own switching.

## Requirements

- macOS 14.2 or later, with Xcode or its Command Line Tools
- An iPhone signed in to the same Apple Account as the Mac
- On both devices: Bluetooth, Wi-Fi and Handoff turned on (Wi-Fi does not have to be connected)
- Headphones already paired with both devices

## Set up the Mac

```sh
./build.sh
open build/AirSwitch.app
```

Allow Bluetooth access if asked. Click the headphones icon in the menu bar and choose your headset.

The app has to be running for the shortcuts to work. To start it automatically, copy it to
Applications and add it under System Settings → General → Login Items.

## Set up the iPhone

1. On the Mac, run `./make-shortcuts.py`. It creates two files in `build/`.
2. Open each file and click **Add Shortcut**. With iCloud sync on, they appear on the iPhone. You can
   also send the files with AirDrop.
3. Connect the headphones to the iPhone and put them on.
4. On the iPhone, edit **To iPhone** and add **Change Playback Destination** (called **Set Playback
   Destination** on some iOS versions) as the last action. Choose your headphones.

Step 4 is manual because the action stores a device known only to your iPhone.

Run the shortcuts only on the iPhone. On the Mac they would turn off the Mac's own Bluetooth. For
quick access, assign them to Back Tap, Control Center or the Home Screen.

## How it works

1. The shortcut copies a short message containing a secret token and a random number.
2. Universal Clipboard delivers it to the Mac, where AirSwitch checks the token.
3. The Mac connects to the headphones or releases them. Meanwhile the iPhone turns its Bluetooth off
   for about 10 seconds, so that it lets go of them too.
4. For **To iPhone**, the last action connects the headphones to the iPhone.

## Limitations

- Tested with one headset, one Mac (Apple silicon, macOS 26) and one iPhone. Other headphones may
  behave differently.
- Each tap replaces the iPhone's clipboard.
- Other Bluetooth accessories on the iPhone, such as a watch, disconnect for about 10 seconds.
- Audio playing on the Mac may continue through its speakers after the headphones leave.

## Privacy

AirSwitch makes no network connections. It reads the clipboard only when the content came from another
device, and never logs what it read. The token is created on your Mac and is included in the generated
shortcuts, so do not share those files.

The log is at `~/Library/Logs/AirSwitch.log`. It lists which apps started playing audio and your
headset's Bluetooth address. Remove those before posting it in an issue.

## License

[MIT](LICENSE). Not affiliated with Apple.
