# TV Remote — your personal remote for your TCL Google TV

A private iPhone app, just for you. It isn't on the App Store and only connects to your TV at **192.168.100.254**.

## What it does
- Power, Input, TV Settings, D-pad + OK, Back, Home, Mute
- Volume and Channel, plus arrows that keep stepping while you hold them
- Rewind, Play/Pause and Fast-forward
- **Real long presses:** a button stays pressed on the TV for as long as your finger is on it. Holding OK opens options menus, and holding Power brings up the power menu.
- **Vibration:** a crisp click on every press, a firm buzz when a hold becomes a long press, and light ticks while volume or channel repeats
- **123** button: number pad with Guide and Info
- **Type** button: use the iPhone keyboard to type into search boxes on the TV
- One-tap Netflix and YouTube

## Install on your iPhone (about 10 minutes)
1. **Xcode:** install Xcode from the Mac App Store (free). It needs version 16 or newer.
2. **Apple ID:** in Xcode, go to **Settings → Accounts**, click **+** and sign in with your normal Apple ID. You don't need a paid developer account.
3. **Open the project:** double-click `TVRemote.xcodeproj`.
4. **Signing:** click the blue **TVRemote** project at the top left, then target **TVRemote**, then **Signing & Capabilities**. For **Team**, pick your name (Personal Team).
5. **Connect the iPhone:** plug it into the Mac with a cable and tap **Trust** on the phone. Choose your iPhone from the device menu at the top of the Xcode window.
6. **Developer Mode** (first time only): on the iPhone go to **Settings → Privacy & Security → Developer Mode**, turn it on and restart the phone.
7. **Run:** press **⌘R** (the ▶︎ button).
8. **Trust the app** (first time only): on the iPhone go to **Settings → General → VPN & Device Management**, tap your Apple ID and tap **Trust**. Then open **TV Remote**.

## First launch
1. Turn the TV on. Your iPhone has to be on the same Wi-Fi.
2. Tap **Start pairing**. When iOS asks about finding devices on your local network, tap **Allow**.
3. Type the 6-character code that appears on the TV. You only do this once.

## Good to know
- **Typing:** first select a search box on the TV, for example in YouTube or Netflix, then tap **Type**.
- **If the TV's address changes:** long-press **My TCL TV** at the top of the remote to enter the new address. To stop it changing, reserve 192.168.100.254 for the TV in your router (often called "DHCP reservation").
- **Turning the TV on from off:** this only works if the TV's network standby is on. Look in **Settings → System → Power and energy** on the TV (the name varies by model).
- **Free Apple ID:** the app stops opening after **7 days**. Plug the phone in and press ▶︎ in Xcode again to renew it. Your pairing is kept.
- **ADB isn't needed.** The app uses the same connection as Google's own TV remote app.
