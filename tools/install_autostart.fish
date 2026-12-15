#!/usr/bin/env fish
# Laptop autostart for the Claude session. No sudo.
#   fish tools/install_autostart.fish            install + enable + start
#   fish tools/install_autostart.fish remove     stop + disable + delete
set repo (realpath (dirname (status filename))/..)
set unit_dir $HOME/.config/systemd/user
set unit ssz-claude.service

if test "$argv[1]" = remove
    systemctl --user disable --now $unit 2>/dev/null
    rm -f $unit_dir/$unit
    systemctl --user daemon-reload
    echo "removed $unit"
    exit 0
end

if not command -q tmux; or not command -q claude
    echo "need tmux and claude on PATH"
    exit 1
end
mkdir -p $unit_dir
# The unit's tmux command uses the claude on the service's PATH: point it at the real binary.
set claude_bin (command -s claude)
sed "s|claude --remote-control|$claude_bin --remote-control|" $repo/tools/systemd/ssz-claude.service >$unit_dir/$unit
systemctl --user daemon-reload
systemctl --user enable --now $unit
echo
systemctl --user --no-pager status $unit | head -8
echo
echo "attach:   tmux attach -t ssz"
echo "stop:     systemctl --user stop $unit"
echo "disable:  systemctl --user disable --now $unit   (or: fish tools/install_autostart.fish remove)"
echo "logs:     journalctl --user -u $unit -e"
echo "Start at boot without logging in (optional, needs your password once): loginctl enable-linger $USER"
