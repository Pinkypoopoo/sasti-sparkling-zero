# Online relay

One small Cloudflare Worker with one Durable Object per room code. Both phones open an outbound WebSocket to it; it hands the
game's own packets (the same ones as on Wi-Fi) from one to the other. It reads nothing, stores nothing after the match, and holds no
secret. The room password is checked by the host's phone.

- `room.js` the rules: two seats, a dropped player keeps the seat for 15 s, 30 packets a second each, 4 new rooms a minute and 30 an
  hour from one address, 20 joins a minute, a lonely host is sent home after 15 minutes.
- `worker.js` runs them on Cloudflare, `local.mjs` on this machine with a delay, jitter and a cut line (gates [28] and [35], no packages).
- Game side: `relay_link.gd`, used by `flame_p5_pvp.gd` in place of its UDP socket. Address: `data/online.json`.

## Put it online (fish)

1. A free Cloudflare account: https://dash.cloudflare.com/sign-up (e-mail, password, confirm the e-mail). The free plan is the default;
   do not choose a paid one, nothing here needs it.
2. Log in. The browser opens once, press Allow:

```fish
cd ~/sasti-sparkling-zero/relay
npx wrangler@4 login
npx wrangler@4 whoami
```

3. Deploy:

```fish
npx wrangler@4 deploy
```

   The first time it asks two things: "Would you like to register a workers.dev subdomain now?" (yes) and "What would you like your
   workers.dev subdomain to be?". That name becomes part of the public address, so take one that says nothing about you. At the end it
   prints the address, like `https://ssz-relay.NAME.workers.dev`.
4. Try it, then switch ONLINE on in the game (with your NAME):

```fish
node test.mjs wss://ssz-relay.NAME.workers.dev --quick
printf '{\n\t"relay": "wss://ssz-relay.NAME.workers.dev"\n}\n' > ../data/online.json
```

The last line reaches the phones with the next patch (no new APK). To take the relay down: `npx wrangler@4 delete`. To see it work:
`npx wrangler@4 tail`. To log out: `npx wrangler@4 logout`.

## What free means (Cloudflare's pricing pages, read on 2026-12-25)

100,000 requests a day for Durable Objects; twenty incoming WebSocket messages count as one request, outgoing ones are free; reset at
00:00 UTC. A match sends about 58 messages a second, so that is roughly nine hours of matches a day for all players together. Over the
limit rooms stop working until the reset; the free plan has no bill.
