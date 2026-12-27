# Zap

Messenger for the players of the server: direct and group chat, unread counts, sent/delivered/read, "typing", a note for people who are offline, and a ringing call with a live text conversation (letter by letter). There is no voice: CC: Tweaked does not capture the microphone.

## Use

On the server computer (with the `nexus-relay` mod in the game): `zap` (or `zap port`; default 80). The first time, it downloads Node and Zap. On the other computers, open `zap.local` in Nexus, or use the "Zap" button that the home page shows when a server is on port 80, or `http://pcID:port`. The history is kept in `/zap/dados/`.

That computer is now the server: `zap` writes a [service](../../docs/node.md#services) in `/nexus/config.json`, and every time Nexus opens there, Zap starts in the background. With Nexus already open (another tab), `zap` leaves it there and returns. `zap off` undoes it. The computer's boot does not change, and computers that only use Zap start no server.

In the background, what the server would print on screen goes to `nexus/logs/zap.log`. Sign-in codes appear on the bottom bar of Nexus, on the screen of the server computer only (never on a monitor, never in the log).

When it starts, Zap registers the name `zap.local`. If the name already belongs to another computer, it warns and keeps going on `http://pcID:port`. Without the mod, `zap.local` can be spoofed by another computer on the network.

## Sign in

- **With a ticket** (mod with `players.ticket`/`redeem`): the browser asks "Sign in to pc1 as Name?" and, once approved, you are in. Only the screen of that computer accepts it, by a click.
- **Verified connection**: after approval, the page reconnects, and the server knows who you are through the game's own [network](../../README.md#game-network-what-is-verified), with no secret stored; the old tokens stop working.
- **With a code** (no ticket, or refused): open the screen of the server computer and type the code it shows into the page. The code is valid for 2 minutes, works once, and only comes out when a single person is at the screen.

## What the identity guarantees, and what it does not

Guarantees: the server never trusts the client. The name comes from the game, through the ticket (tied to the computer of whoever signs in, to the server computer and to a one-time challenge), through the verified connection, or through `players.using()` on the server computer itself. The page does not choose the server of the ticket.

Does not guarantee:
- The sign-in stays in the page (until the browser is closed). Whoever uses that browser with the page open speaks in your name.
- Without the mod, whoever answers as `zap.local` in your place receives what the page stored for that name, including the token.
- The ticket proves you were at that computer's screen, not that its program is honest.
- Whoever you convince (by giving them the code) gets in as you.
- rednet is not encrypted: anyone listening can read the messages. On an unverified connection, the sender number can also be forged, and the token can be copied. On a verified one there is no token and no way to forge it, but the first load, before approval, is not verified.
- Whoever opens the server computer can read the history in `dados/`. Keep it protected.
- A computer that keeps trying can burn codes (5 errors) and get in the way of whoever is trying to sign in.
- Codes and tokens come from `Math.random`, which is not a cryptographic generator.

## Limits

- History: two alternating copies of up to 32 KB in `dados/`, plus a journal of up to 8 KB with what came after (so each message does not rewrite everything); the oldest messages go first, even unread ones.
- 500 characters per message, 64 players, 20 groups, 24 connections, 3 screens per player.

## What the browser and Node need

- Browser: `window.WebSocket` and `AudioContext` (the ring plays on the speaker, after a tap on the page; the screen flashes anyway).
- Node: `http`, `ws`, `fs`, `path`, `events` and `require('craftos').players` (with `redeem` for the ticket).
