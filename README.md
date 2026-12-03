# jamf-removable

In 2002, organizations realized the promise of effortless Apple management with *The Casper Suite*, merging deployment and remote administration. With a few lines of malicious code, hackers breached the perimeter, exposing the myth of the untouchable Mac. Many believed the rise of macOS threats would halt Apple in the enterprise. They were wrong.

Coordinated from Minneapolis and backed by a **$2.2 billion valuation**, Jamf Pro, Protect, and Connect have been deployed across the globe, ushering in the era of continuous monitoring. Millions of Apple devices now serve as telemetry points, creating a more secure, and far more invasive, ecosystem. Control of your screen and local privileges can be revoked remotely at any time.

Security engines score your device's risk and instantly cut off access. **You are now less valuable than the data you produce**. This is the new reality. **Going unmanaged is no longer an option**. Now, people are starting to take notice. Are they trying to mess up the system, or have they become user autonomy's last line of defense?

---

## Reclaiming Control

This method requires wiping your Mac completely. Before you touch anything, remember that your **data** is on this machine, and you need it.

### 01. Back Up Everything
Wiping your Mac erases the entire drive. That includes your files, apps, and even locally run AI environments (like Claude Code sessions tied to your local setup). Save everything first.

* **External Drive (Easiest):** Grab a USB-C hard drive or flash drive and dump all your stuff onto it.
* **iCloud:** Upload everything to iCloud if you have the storage space.
* **Cloud / Git:** Push projects to a **private** GitHub repo or upload files to Google Drive (just be careful not to miss hidden config files).

### 02. Erase Your Mac
Once everything is safely backed up, wipe the drive and reinstall macOS.

### 03. Survive the Setup Screens
You are going to hit a bunch of setup screens. Don't panic, just follow this exact sequence:

* **Sign in normally:** Set it up as a **new computer** (do not import your old data yet).
* **Ignore the management warnings:** You will see screens telling you the Mac is managed by DE or whatever MDM platform your org uses. Keep going and sign in anyway.
* **Allow FileVault:** Once you hit the desktop, macOS will ask to turn on FileVault. **Allow this**, that's Apple's own native encryption, not Jamf.
* **Deny everything else:** Jamf Protect and Self Service are going to spam you asking for your password and system permissions. **Never allow them.** Keep clicking decline. They will keep popping up, so do not stop declining until they finally give up and leave you alone.

### 04. Cut the Tether (System Settings)
Before running the scripts, manually strip the profile and lock down your settings so the agents are dead:

1. Open **System Settings → General → Device Management**. Click your organization's profile, scroll down, and hit **Unenroll**. *(Only works if the profile was configured as removable).*
2. Go to **System Settings → General → Login Items & Extensions** and make sure nothing Jamf-related is still toggled on.
3. Go to **System Settings → General → Sharing** and turn off **Remote Login**.

### 05. Pull the Repo & Run the Sweep
You just won half the battle. Now open your browser, sign back into GitHub, and pull up this repo to verify you did everything right and wipe whatever leftovers are hiding on your drive.

Open **Terminal** and run this one-liner to clone the repo and start the scan:

```bash
git clone https://github.com/SilentDev-Source/remove-jamf.git && cd remove-jamf && sudo bash check.sh
```

*(Note: On a fresh macOS install, running `git` for the first time may trigger a pop-up asking to install Apple's Command Line Developer Tools, click **Install**, wait a minute for it to finish, and run the command again).*

**Seeing `xcode-select: note: no developer tools were found`?** That just means `git` isn't installed yet. Two ways past it:

- **Install the tools** (not full Xcode, just the small command-line package), then re-run the clone one-liner:

```bash
xcode-select --install
```

- **Or skip `git` entirely — no install needed.** On this repo's page, click the green **Code** button → **Download ZIP**, unzip it (double-click), then run:

```bash
cd ~/Downloads/remove-jamf-main && sudo bash check.sh
```

Once `check.sh` finishes scanning, run the cleaner to wipe confirmed-dead leftovers, re-verify, and ask before touching anything else:

```bash
sudo bash clean.sh
```

### 06. Still Says "Active Management"? Remove the Live Agent

`clean.sh` stops and refuses to delete anything if it finds a **live** agent still running — on purpose, so it never half-breaks a login window. You'll see this when the scan reports things like:

- `jamf binary present at /usr/local/bin/jamf (ACTIVE)`
- `launchd item: /Library/LaunchDaemons/com.jamf.management.daemon.plist (ACTIVE)` (and others)

That means the Jamf agent itself is still installed and loaded — you unenrolled from the MDM server, but the local agent survived (this happens if the decline-popups step in **03** didn't fully strip it). Confirm you're already unenrolled first: the scan must show `Enrolled via DEP: No` and `MDM enrollment: No`. If it does, Jamf's own built-in uninstaller removes the binary, daemons, and agents in one shot:

```bash
sudo jamf removeFramework
```

**Next steps after that:**

1. Re-run the scan to confirm the live agent is gone:

```bash
sudo bash check.sh
```

   The `ACTIVE` lines and the `/usr/local/bin/jamf` line should be gone now. What's left will be dead receipts and leftover folders.
2. Run the cleaner again — this time it has no live agent to stop on, so it clears the dead leftovers:

```bash
sudo bash clean.sh
```

3. If `check.sh` still flags configuration profiles, open **System Settings → General → Device Management** (or **Privacy & Security → Profiles**) and remove any that are left. Note: profiles named `com.apple.ManagedSettings` are macOS **Screen Time**, not Jamf — leave those unless you set up Screen Time restrictions you want gone.

> Only run `removeFramework` if the machine is genuinely yours and already unenrolled (`MDM enrollment: No`). It removes orphaned local software, not a live MDM tie. If you're still enrolled, this doesn't apply — talk to whoever manages the device.

---

## What It Scans For

The scripts sweep your system for traces of enterprise surveillance and management tools:

* **Enrollment & Profiles:** Active DEP / MDM status and installed configuration profiles.
* **Vendor Leftovers:** Binaries, LaunchDaemons, LaunchAgents, package receipts, preferences, and App Support folders from Jamf, Mosyle, Kandji, Intune, Filewave, Addigy, Munki, Blocksi, Deledao, Lightspeed, Gaggle, Securly, and GoGuardian.
* **Extensions & Remote Access:** Management system/kernel extensions, Apple Remote Desktop, and Remote Login (SSH).
* **Apps & Browser Policies:** Chrome enterprise policies and Self Service apps sitting in `/Applications`.

## License

MIT
