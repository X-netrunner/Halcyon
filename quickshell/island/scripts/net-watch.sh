#!/usr/bin/env bash
# Wakes the network feed (`hx net` / net.sh) the moment a network interface or address appears, goes away or changes: a phone's USB
# tethering plugged in or out, a cable, Wi-Fi joining or leaving. Without it the feed only looks again on its own timer, and that
# timer is stretched while a game keeps every core busy (Adaptive) or Background refresh is Relaxed / Slow, so the bar could show the
# old state for up to a minute.
# One idle `ip monitor` (it sleeps in the kernel until something changes: no polling, no CPU), one tiny poke per change.
wake="${XDG_RUNTIME_DIR:-/tmp}/halcyon-net.wake"
command -v ip >/dev/null 2>&1 || exit 0
poke() { [ -p "$wake" ] && printf '\n' 1<>"$wake"; }     # RDWR open: never blocks, even when the feed is not reading
ip monitor link address 2>/dev/null | while IFS= read -r _; do
  # one plug-in is a burst of lines: wait until it has been quiet for 0.4 s, then poke once
  while read -r -t 0.4 _; do :; done
  poke
done
