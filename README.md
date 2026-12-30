# Spotify + Spicetify installer for Arch Linux

A small Bash installer that sets up Spotify and Spicetify on Arch Linux. It installs the official Spotify client, downloads the latest Spicetify release from GitHub, configures it, applies it, and installs Spicetify Marketplace.

## What it does

- Installs `spotify-launcher` from Arch's official `extra` repository and lets it download the official Spotify client into your home directory.
- Uses an existing `/opt/spotify` installation instead when one is found, and grants write access as required by Spicetify.
- Downloads the latest Spicetify CLI release into `~/.spicetify` and adds it to your shell `PATH`.
- On the first run, opens Spotify so you can log in for at least 60 seconds. Spotify needs this before Spicetify can patch it.
- Sets Spicetify's `spotify_path` and `prefs_path`, then runs `spicetify auto`.
- Installs Spicetify Marketplace from its official installer.

## Requirements

- Arch Linux on `x86_64`
- A normal user account (do not run the script as root or with `sudo`)
- `sudo` or `doas`
- A graphical desktop session for the first Spotify run
- An internet connection

## Usage

```bash
git clone https://github.com/stanschols1-lgtm/spotify-arch-installer.git
cd spotify-arch-installer
chmod +x install.sh
./install.sh
```

Options:

- `--no-marketplace` skips Spicetify Marketplace.
- `-h`, `--help` shows help.

During a fresh setup, Spotify opens. Log in, wait at least 60 seconds, close Spotify, and then press Enter in the terminal. The script continues automatically.

After setup, open a new terminal (or reload your shell configuration) so `spicetify` is on your `PATH`. Launch Spotify normally from your application menu.

## Updating

Spotify updates can replace patched files. After a Spotify update, run:

```bash
spicetify backup apply
```

To update Spicetify itself, run:

```bash
spicetify update
```

You can also run `./install.sh` again. It downloads the latest Spicetify release and uses the existing Spotify installation.

## Notes

- The script downloads Spicetify from the official `spicetify/cli` and `spicetify/marketplace` GitHub projects.
- If Spotify is already installed from the AUR as `spotify`, it is used from `/opt/spotify`; the AUR package is not built or installed by this script.
- If a Spotify update breaks Spicetify, wait until the Spicetify team publishes a compatible release, then run `spicetify update` and `spicetify restore backup apply`.
- This project is not affiliated with Spotify or Spicetify.
