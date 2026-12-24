# Online relay

One small Cloudflare Worker with one Durable Object per room code. Both phones open an outbound WebSocket to it; it hands the
game's own packets (the same ones as on Wi-Fi) from one to the other. It reads nothing, stores nothing after the match, and holds no
secret. The room password is checked by the host's phone.

- `room.js` the rules: two seats, a dropped player keeps the seat for 15 s, 30 packets a second each, 4 new rooms a minute and 30 an
  hour from one address, 20 joins a minute, a lonely host is sent home after 15 minutes.
- `worker.js` runs them on Cloudflare, `local.mjs` on this machine with a delay, jitter and a cut line (gate [28], no packages).
- Game side: `relay_link.gd`, used by `flame_p5_pvp.gd` in place of its UDP socket. Address: `data/online.json`.

## Put it online (fish)

```fish
cd ~/sasti-sparkling-zero/relay
npx wrangler@4 login
npx wrangler@4 deploy
```

`login` opens the browser once. `deploy` prints an address like `https://ssz-relay.YOURNAME.workers.dev`. Then, with your own name:

```fish
node test.mjs wss://ssz-relay.YOURNAME.workers.dev --quick
printf '{\n\t"relay": "wss://ssz-relay.YOURNAME.workers.dev"\n}\n' > ../data/online.json
```

The last line switches ONLINE on in the game; it reaches the phones with the next patch (no new APK). To take the relay down:
`npx wrangler@4 delete`. To see it work: `npx wrangler@4 tail`.
