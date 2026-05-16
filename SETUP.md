# Setting up GOES-19 Viewer on another Mac

These steps put a double-clickable **GOES19Viewer.app** on the Desktop of your
dad's Mac. You build it once on his machine; after that he just double-clicks
the Desktop icon — no Terminal, no developer knowledge needed.

**Requirement:** his Mac must run **macOS 14 (Sonoma) or later**.

---

## 1. Copy the project over

Copy the entire `goes_viewer` project folder to his Mac — USB drive, AirDrop,
or file sharing, whatever's easiest. Put it somewhere it can stay, such as his
home folder or Documents. (Don't run it from a USB drive.)

## 2. Install the build tools — one-time, a few minutes

Open **Terminal** (press ⌘-Space, type `Terminal`, press Return) and run:

```sh
xcode-select --install
```

A dialog appears — click **Install** and let it finish (a 1–2 GB download). If
it reports the tools are already installed, you're good — skip ahead.

## 3. Build the app

In Terminal, type `cd` followed by a space, then **drag the `goes_viewer`
folder from Finder onto the Terminal window** — that pastes its location — and
press Return. Then run:

```sh
bash package-app.sh
```

It compiles the app and drops **GOES19Viewer.app on the Desktop**. The first
build takes a minute or two; later rebuilds are quick.

## 4. Connect to the imagery share

In Finder: **Go ▸ Connect to Server…** (⌘K), enter the SMB address of the
imagery share (the same `smb://…` address you use on your own Mac), and
connect. It mounts under `/Volumes/`.

## 5. Launch it

Double-click **GOES19Viewer.app** on the Desktop. The first time, click
**Choose Folder…** and select the GOES-19 imagery folder on the share — point
at the *parent* folder (e.g. `…/GOES-19/Full Disk`) so it follows new scan
folders automatically. That choice is remembered for every launch afterward.

Because the app was built right there on his Mac, macOS launches it with no
security warnings.

---

## Optional: start automatically at login

So the viewer and its imagery share come back on their own after a reboot:

- **System Settings ▸ General ▸ Login Items** — under "Open at Login" click the
  **+** and add **GOES19Viewer.app** from the Desktop.
- In the same list, add the mounted imagery share so it remounts at login.

## Updating later

If you change the project, copy the updated folder over his old one and run
`bash package-app.sh` again — it rebuilds and refreshes the Desktop app.

## If something looks off

- **"Mount unavailable, retrying…"** — the imagery share isn't connected
  (step 4). The viewer recovers on its own once it's back.
- **A prompt about accessing files on a network volume** — click **Allow**.
- **"No imagery in last 30 minutes"** — nothing in scope is newer than 30
  minutes. Check that you chose the *parent* folder, not one old scan folder.
- Keyboard shortcuts and the image-type glossary work exactly as described in
  `README.md`.
