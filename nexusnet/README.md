# NexusNet

One `/shared` folder, the same on every computer of the base, synced by modem. One computer is the LAB; the others find it by themselves.

## Install

Attach a modem to each computer (an Ender Modem has no distance limit). In the browser, open Nexus and choose **NexusNet**:

- on one computer, choose **This PC is the LAB**;
- on the others, **Create /shared here**.

The PC restarts. From then on it starts, syncs and updates by itself. Without the browser, do the same in the terminal (`lab` or `pc`):

```
wget run https://raw.githubusercontent.com/MapreeDev/Nexus-CraftOS/main/nexusnet/install.lua lab
```

Your existing `startup.lua` keeps running, as `/startup-antigo.lua` (original in `/startup.bak`). There can be only one LAB. To change it, turn the current one into a normal PC and pick another.

## Use

- Everything in `/shared` appears on the other PCs in a few seconds. Deleting also applies to all.
- If two PCs edit the same file, one of the versions stays beside it, with the ending `.conflito`.
- `/server/nexusnet sync` shows at once what failed; the history is in `/nexusnet.log`.
- Empty folders are not synced.
- In programs: `local net = require("/server/nexusnet").connect()`, with `net:set`, `net:get`, `net:send` and `net:receive`.

There is no password: any computer in modem range can read and change `/shared`. For your own network and password, run `/server/nexusnet config` on every computer and restart. The password travels unencrypted: it prevents mistakes, not break-ins.

## Publish a version

Raise `VERSION` in `nexusnet.lua`, run `test/run.sh` and push to `main`. The LAB checks every 5 minutes and tells the others. Each PC downloads the program from GitHub, never from the LAB. A version that is incomplete or does not load is refused, and the previous one stays.
