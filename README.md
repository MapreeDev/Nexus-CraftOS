# Nexus

**English** · [Português](README.pt.md)

Nexus is a web browser for computers in [CC: Tweaked](https://tweaked.cc), the Minecraft computer mod. It is written in Lua and runs on the in-game computer.

It is portable: you install it on a computer and use it. There is also a server mod, the relay. **The relay is optional**, and so is a graphics card for it.

## What you can do

- Open real websites, with colours, columns, big titles and pictures (JPEG, PNG, SVG, WebP).
- Read them on the computer and on monitors at the same time. Each screen gets its own drawing.
- Fill in forms and log in to sites.
- Run pages that use JavaScript (not all of them work).
- Open files from the computer and from floppy disks.
- Visit sites that other computers host in the game.
- Share a folder between computers ([NexusNet](nexusnet/README.md)).
- Run JavaScript programs, much like Node ([guide](docs/node.md)).
- With the relay: watch videos with sound, play Doom, chat with [Zap](apps/zap/README.md).
- Run [services](docs/node.md#services) (a chat server, your own scripts) in the background while Nexus is open.

## Install

You need:

- an **Advanced Computer** (the gold one), for colours and mouse;
- the HTTP API turned on in the server settings.

Type this on the in-game computer:

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/install.lua
```

The installer asks up to two things:

1. **Language**: English or Portuguese.
2. **Where to install**: this computer, or a disk in a drive. It only asks when a drive with a disk is connected.

A standard floppy is too small. If you install on a bigger disk, keep the disk in the drive.

To answer in the command itself, add `--lang en` or `--lang pt`, and `--to computer` or `--to disk`. With any of these, the installer asks nothing.

### Space

A computer usually has 1 MB. Nexus takes about 400 KB. The rest is downloaded the first time you use it:

| Part | Downloaded when | Size (about) |
|---|---|---|
| JavaScript | a page has scripts | 350 KB |
| Node | you run `node` or `zap` | 95 KB, plus JavaScript |
| Zap | you run `zap` | 36 KB |
| Graphics card (WebGPU) | a page uses it | 36 KB |
| WebP pictures | a page has one | 33 KB |
| Doom | you open Doom | 12 KB |
| Video player | you open a video | 10 KB |
| File explorer | you open "Files" | 10 KB |
| Game network check | you approve a site in the game network | 3 KB |
| Portuguese texts | you choose Portuguese | 15 KB |

When the disk gets full, Nexus removes parts that no running program or service uses, the least recently used first, and says what it freed. They download again when needed. Your files and saved data stay. If there is no network or no space, the screen says so and nothing is left half installed.

### Update

When a new version is out, the home page shows an **Update** button. `nexus update` gets the latest files at any time, even without a new version number; running the install command again does the same. The parts you already have stay.

## First steps

1. Type `nexus` and press Enter. The home page opens.
2. Click **Search or open a site** (or just start typing), write an address or some words, press Enter.
3. Click links to follow them. Scroll with the mouse wheel.
4. Put an Advanced Monitor next to the computer if you want a bigger screen. Touch it to click.
5. Press **Ctrl+T** to quit.

You can also go straight to a site: `nexus tweaked.cc`.

The link **Idioma/Language** at the bottom of the home page changes the language.

## Keys

| To do this | Press |
|---|---|
| Write an address or search | click the top bar, or just type |
| Go back / forward | `<` `>` on the bar, Backspace or Left / Right |
| Reload | `R` on the bar, or F5 |
| Scroll | mouse wheel, Up / Down, Page Up / Down, Home / End |
| Zoom | Ctrl with `+`, `-` or `0`, or `-` `+` at the bottom of the screen |
| Next / previous field | Tab / Shift+Tab |
| Clear a field | Ctrl+U |
| Send a form | Enter |
| Quit | Ctrl+T |

In the video player: Space pauses, Left / Right jump 10 seconds, Up / Down change the volume, Backspace leaves.

## Things to type in the address bar

| Type | Result |
|---|---|
| `tweaked.cc` | opens the site |
| any words | searches on DuckDuckGo |
| `yt cats` | searches YouTube (needs the relay) |
| `sc lofi` | searches SoundCloud (needs the relay) |
| `play cats` or `play <address>` | opens the video player (needs the relay) |
| `nexusnet` | shared folder page |
| `local/dados` | what sites saved on this computer |
| `local/rede` | `.local` sites that are online in the game |
| `name.local`, `pc3:8080` | a site hosted by another computer |
| `home` | home page |

## With and without the relay

| Without the relay | The relay adds |
|---|---|
| Websites, pictures, forms, logins, JavaScript | Video with sound: YouTube, SoundCloud, videos on sites, video files on your disk |
| Monitors, and a list of every attached peripheral | Doom (the server owner turns it on) |
| Files: pages, text, pictures, `.dfpwm`, `.bimg`, `.nfp` | A public internet address for a program on your computer (off by default) |
| Sites between computers, `.local` names, NexusNet, Node | 3D graphics (WebGPU), if it also has a graphics card |

Some things work only when the relay is installed **as a mod** on the game server:

- `.local` names that nobody else can fake;
- knowing which player is at a computer, and verified connections;
- [Zap](apps/zap/README.md), the messenger (it uses that to know who you are);
- saved Doom games.

## For server owners

1. Download `nexus-relay.jar` from the [releases page](https://github.com/MapreeDev/Nexus-CraftOS/releases/latest).
2. Put it in the `mods` folder of a NeoForge 1.21.1 server with CC: Tweaked.
3. Restart the server.

Players install nothing extra. The relay can also run outside the game. Options, Doom, public addresses, the graphics card and security are in [relay/README.md](relay/README.md).

## Videos and sound

Put a speaker next to the computer to hear them. On a page with a video, Nexus shows a button to play it. A video file opened in **Files** can be up to 8 MB.

### Update every device at once

One computer, the central, updates Nexus on all the others: computers, pocket computers and turtles.

1. On the central, open **Devices** and press **Make this the central**. It restarts. Leave it on, with a modem.
2. On each device, once: attach a modem, run `nexus update` and then `nexus join`. Type the code that **Devices** shows on the central, or press Enter to only allow updates. It restarts.
3. From then on, press **Update all** in **Devices** (or run `nexus update all` on the central).

The page shows what happened to each device. One that is off or out of range is updated as soon as it is back. An open Nexus reopens by itself, and other programs keep running. `nexus leave` takes a device out.

The order says only "update": the files always come from this repository. It is not protected: anyone with a modem in range can pretend to be the central and make a device download the published Nexus again.

### Open and name devices from the central

A device that joined with the code can be used from the central: in **Devices**, **open** shows its terminal and **name** changes its name. The same in the shell, by number or name:

```
nexus ssh 7
nexus name 7 Iron mine
```

Leave with `exit`, F10 or the **[x]** on the last line. Ctrl+T ends the program running there. The remote terminal is a new one: the screen of the device does not change.

Messages are encrypted and signed, and each device has its own key. Whoever can use the central can use all of them, so keep it safe and do not show the code.

### Speakers in other rooms, without cables

The sound of a video can also play on speakers of other computers.

1. In each room, put a computer with Nexus, a modem and a speaker. Open **Sound**, write a name and press **Use as a speaker** (or run `nexus speaker`). It starts again with the computer.
2. On the computer that plays the videos, open **Sound** and tick the speakers.

They all play at the same instant. A speaker that lost sound to lag stops and comes back in step by itself; if you hear an echo after walking back from far away, press **S** in the player and all of them start again together.

Each speaker computer passes the sound on, so far rooms are reached through near ones. A speaker obeys one computer at a time. This is not protected: anyone with a modem in range can listen or pretend to be your computer.

## Your saved data

Nexus keeps logins that you asked to "remember" in the file `/.nexus-dados`.

**Anyone who can use this computer, or has access to the world files, can read it.** It is not encrypted. On a shared computer, do not tick "remember me", and delete the data when you finish (`local/dados`).

## Game network: what is verified

Computers talk through modems (rednet). Anyone with a modem can listen, and can pretend to be another computer. So a site on another computer is marked as **not verified**.

With the relay as a mod, Nexus can check it. When a site asks to sign you in and you approve, later pages from it are marked as **verified**: they really come from that computer, and nobody changed them on the way.

It does **not** hide anything: others can still read the traffic. The page you saw before approving was not checked, so reload it. The check lasts until you close the browser.

## Problems and fixes

| Problem | What to do |
|---|---|
| `wget` fails | Ask the server owner if the HTTP API is on. |
| "Not enough space" | Delete files you do not need, or install on a bigger disk. |
| No colours, clicks do nothing | Use an Advanced Computer and Advanced Monitor. |
| A video shows only a picture and a title | The server has no relay. |
| Video without sound | Put a speaker next to the computer. |
| A page looks empty or broken | It may need more JavaScript than Nexus can run. Try `set nexus.js false` before `nexus`. |
| The bar says the JavaScript is too big | The page's scripts are over the limit (400 KB each, 1.5 MB in total). |
| Doom or a public address says it is off | The server owner has to turn it on. |
| Nexus is on a disk and does not start | Put the disk back in the drive. |

To turn JavaScript on again: `set nexus.js true`.

## Honest limits

- The screen has **16 colours** at a time, and everything is drawn with text characters. Pictures and pages look rough.
- **Some sites do not open** or look incomplete: very large pages, sites built on heavy JavaScript, and sites that block unknown browsers.
- **No DRM.** Protected videos do not play. Videos behind a login or captcha do not play either. Nexus does not get around any block.
- YouTube may refuse to give a video.
- Some SoundCloud tracks are protected or only for subscribers: those do not play.
- Forms do not upload files.
- A computer in the game is slow. Heavy pages take a while.

## For programmers

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Nexus is licensed under AGPL-3.0-or-later ([LICENSE](LICENSE)). The code in `relay/`, including Doom, is licensed under GPL-3.0-or-later ([relay/LICENSE](relay/LICENSE)), because it uses GPL components.
