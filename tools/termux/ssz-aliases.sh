#!/usr/bin/env bash
# shellcheck shell=bash
# source this from ~/.bashrc in Termux:  source ~/sasti-sparkling-zero/tools/termux/ssz-aliases.sh
SSZ_DIR="${SSZ_REPO:-$HOME/sasti-sparkling-zero}"
ssz-start() {
	if [ -f "$HOME/.ssz-watch.pid" ] && kill -0 "$(cat "$HOME/.ssz-watch.pid")" 2>/dev/null; then
		echo "already running (pid $(cat "$HOME/.ssz-watch.pid"))"
		return
	fi
	nohup bash "$SSZ_DIR/tools/termux/ssz-watch.sh" >/dev/null 2>&1 &
	echo $! >"$HOME/.ssz-watch.pid"
	echo "started (pid $!)"
}
ssz-stop() {
	if [ -f "$HOME/.ssz-watch.pid" ] && kill -0 "$(cat "$HOME/.ssz-watch.pid")" 2>/dev/null; then
		kill "$(cat "$HOME/.ssz-watch.pid")" && rm -f "$HOME/.ssz-watch.pid" && echo stopped
	else
		echo "not running"
	fi
}
ssz-status() { if [ -f "$HOME/.ssz-watch.pid" ] && kill -0 "$(cat "$HOME/.ssz-watch.pid")" 2>/dev/null; then echo "running"; else echo "stopped"; fi; tail -n 5 "$HOME/.ssz-watch.log"; }
ssz-log() { tail -n "${1:-30}" "$HOME/.ssz-watch.log"; }
