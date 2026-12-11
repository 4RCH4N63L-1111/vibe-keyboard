#!/bin/bash
# Sets up the vibe coding mini keyboard (Jieli USB 4c4a:4155, built-in mic) on
# an Omarchy machine. Needs Omarchy 4 or later.
#
#   Microphone   hold to talk, release to insert the text
#   Yes          Enter (what the key already sends)
#   No           Escape
#   Yes Always   "2" in a terminal (Claude Code's "don't ask again"), else Ctrl+Enter
#
# Usage: bash install.sh
#
# The first run sets the keyboard up. Running it a second time removes it and
# restores the settings from before. A third run sets it up again, and so on.
# "bash install.sh --uninstall" always removes, never installs.
#
# Run it as your normal user, from a terminal on the desktop.
#
# The key shortcuts go in ~/.config/hypr/mini-keyboard.lua and apply only to the
# mini keyboard. Dictation uses omarchy-dictation (4.5 and later, Superwhisper
# by default), or Voxtype on 4.0.

set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
hypr_dir="$config/hypr"
bindings="$hypr_dir/bindings.lua"
module="$hypr_dir/mini-keyboard.lua"
require_line='require("hypr.mini-keyboard")'
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/vibe-keyboard"
state="$state_dir/original-settings"
backend_file="$config/omarchy/defaults/dictation"
voxtype_conf="$config/voxtype/config.toml"
mic_pattern='^alsa_input[.]usb-Jieli_Technology_USB_Composite_Device'

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32mok\033[0m  %s\n' "$*"; }
warn() { printf '  \033[33m!!\033[0m  %s\n' "$*"; }
die()  { printf '\n\033[31mStopped:\033[0m %s\n' "$*" >&2; exit 1; }

has() { command -v "$1" >/dev/null 2>&1; }
keyboard_present() { grep -qi 'Vendor=4c4a Product=4155' /proc/bus/input/devices; }
find_mic() { pactl list short sources 2>/dev/null | awk -v p="$mic_pattern" '$2 ~ p { print $2; exit }'; }
config_errors() { hyprctl configerrors 2>/dev/null | sed '/^[[:space:]]*$/d'; }
remove_require() { [[ ! -f $bindings ]] || sed -i '/^require("hypr\.mini-keyboard")$/d' "$bindings"; }
installed() { [[ -f $module ]]; }

reload() { hyprctl reload >/dev/null 2>&1 || true; }

# --- checks ------------------------------------------------------------------

[[ $EUID -ne 0 ]] || die "run this as your normal user, without sudo."
for c in hyprctl pactl; do
  has "$c" || die "'$c' was not found. This script needs Omarchy with Hyprland."
done
hyprctl version >/dev/null 2>&1 && [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] ||
  die "run this from a terminal inside the Hyprland desktop, not over SSH."

if [[ ! -f $bindings ]]; then
  [[ -f $hypr_dir/hyprland.conf ]] &&
    die "this script needs Omarchy 4 or later. Upgrade Omarchy, then run it again."
  die "$bindings is missing. Is this an Omarchy machine?"
fi
mode=lua

saved() { sed -n "s/^$1=//p" "$state" 2>/dev/null | head -n1; }
set_saved() { sed -i "s|^$1=.*|$1=$2|" "$state"; }

voxtype_device() { sed -n 's/^device[[:space:]]*=[[:space:]]*"\(.*\)".*/\1/p' "$voxtype_conf" 2>/dev/null | head -n1; }
set_voxtype_device() {
  [[ -f $voxtype_conf ]] || return 1
  if grep -q '^device[[:space:]]*=' "$voxtype_conf"; then
    sed -i "0,/^device[[:space:]]*=.*/s||device = \"$1\"|" "$voxtype_conf"
  else
    sed -i "0,/^\[audio\]/s||[audio]\ndevice = \"$1\"|" "$voxtype_conf"
  fi
  grep -q "^device = \"$1\"" "$voxtype_conf" || return 1
  systemctl --user try-restart voxtype.service 2>/dev/null || true
}

# Written once, before anything changes. An install that stopped halfway keeps
# its first record, so the true originals are never overwritten.
save_original_settings() {
  [[ -f $state ]] && return 0
  local had=no mic="" toggle="" hold="" shortcuts backend=""
  if has superwhisper && has jq; then
    had=yes
    mic=$(superwhisper audio show |
      jq -r 'if .config.useDefaultInputDevice == true then "" else .config.audioInputDeviceId // "" end')
    shortcuts=$(superwhisper shortcuts show)
    toggle=$(jq -r '.shortcuts.toggle // ""' <<< "$shortcuts")
    hold=$(jq -r '.shortcuts.hold // ""' <<< "$shortcuts")
  fi
  has omarchy-default-dictation && backend=$(omarchy-default-dictation 2>/dev/null || true)
  mkdir -p "$state_dir"
  printf '%s\n' "mode=$mode" "backend=$backend" "had_superwhisper=$had" "mic=$mic" \
    "toggle=$toggle" "hold=$hold" "ran_installer=no" "had_voxtype=$(has voxtype && echo yes || echo no)" \
    "voxtype_device=$(voxtype_device)" "voxtype_changed=no" > "$state.tmp"
  mv "$state.tmp" "$state"
}

uninstall() {
  say "Removing the mini keyboard"
  local problems=false
  remove_require
  rm -f "$module"
  reload
  ok "key shortcuts removed"

  if [[ ! -f $state ]]; then
    warn "no record of the original settings, so dictation was left as it is"
    $problems && die "some parts were not removed (see above)."
    return 0
  fi

  say "Restoring the original settings"
  local old_backend old_mic value key answer
  old_backend=$(saved backend)
  old_mic=$(saved mic)

  if [[ $(saved voxtype_changed) == yes ]] && [[ -f $voxtype_conf ]]; then
    value=$(saved voxtype_device)
    if set_voxtype_device "${value:-default}"; then
      ok "Voxtype microphone: $(voxtype_device)"
    else
      warn "could not restore Voxtype's microphone in $voxtype_conf"
      problems=true
    fi
  fi

  if [[ $(saved had_superwhisper) == yes ]] && has superwhisper; then
    if superwhisper audio select "$old_mic" >/dev/null 2>&1; then
      ok "dictation microphone: ${old_mic:-system default}"
    elif superwhisper audio select "" >/dev/null 2>&1; then
      warn "the previous microphone isn't available, so the system default is used"
    else
      warn "could not restore the dictation microphone"
      problems=true
    fi
    # Omarchy's installer changes these two, so only undo them if it ran.
    if [[ $(saved ran_installer) == yes ]]; then
      for key in toggle hold; do
        value=$(saved "$key")
        superwhisper shortcuts set "$key" "${value:-none}" >/dev/null ||
          { warn "could not restore Superwhisper's $key shortcut"; problems=true; }
      done
    fi
  fi

  if [[ $(saved ran_installer) == yes ]] && has omarchy-dictation-use; then
    if [[ -n $old_backend ]]; then
      if omarchy-dictation-use "$old_backend"; then
        ok "dictation app: $old_backend"
      else
        warn "could not switch dictation back to $old_backend"
        problems=true
      fi
    elif [[ $(saved had_superwhisper) == yes ]]; then
      rm -f "$backend_file"
      ok "dictation app: none selected, as before"
    fi
    if [[ $(saved had_superwhisper) == no ]] && has superwhisper; then
      answer=""
      read -rp "  This script installed Superwhisper. Remove it too? [Y/n] " answer || answer=n
      if [[ $answer == [nN]* ]]; then
        superwhisper audio select "" >/dev/null 2>&1 || true
        ok "Superwhisper kept, using the system's default microphone"
      elif omarchy-remove-dictation-superwhisper; then
        ok "Superwhisper removed"
      else
        warn "could not remove Superwhisper"
        problems=true
      fi
    fi
    reload
  elif [[ $(saved ran_installer) == yes && $(saved had_voxtype) == no ]] && has voxtype; then
    answer=""
    read -rp "  This script installed Voxtype. Remove it too? [Y/n] " answer || answer=n
    if [[ $answer == [nN]* ]]; then
      ok "Voxtype kept"
    elif has omarchy-voxtype-remove && omarchy-voxtype-remove; then
      ok "Voxtype removed"
    else
      warn "could not remove Voxtype"
      problems=true
    fi
  fi

  if $problems; then
    die "some settings were not restored (see above). Run 'bash install.sh --uninstall' to try again."
  fi
  rm -f "$state"
  rmdir "$state_dir" 2>/dev/null || true
}

case "${1:-}" in
  "")
    if installed; then
      uninstall
      say "Done. Run this script again to set the keyboard back up."
      exit 0
    fi
    ;;
  --uninstall)
    installed || [[ -f $state ]] || die "the mini keyboard isn't set up by this script, so there is nothing to remove."
    uninstall
    say "Done."
    exit 0
    ;;
  *) die "unknown option '$1'. Usage: bash install.sh [--uninstall]" ;;
esac

if grep -q 'jieli-technology-usb-composite-device' "$bindings"; then
  die "this machine already has mini keyboard shortcuts, added by hand in $hypr_dir. Nothing was changed."
fi

# --- keyboard ----------------------------------------------------------------

say "1/4  Looking for the keyboard"
if ! keyboard_present; then
  echo "  Plug the mini keyboard in now (waiting up to 60 seconds)..."
  for _ in {1..60}; do
    keyboard_present && break
    sleep 1
  done
fi
keyboard_present || die "the mini keyboard was not found. Check the cable and run this again."
ok "mini keyboard found"

# --- dictation ---------------------------------------------------------------

say "2/4  Setting up dictation"
save_original_settings
backend=""
start_cmd=""
stop_cmd=""
if has omarchy-dictation; then
  # Omarchy 4.5 and later: one dictation command, several apps behind it.
  has jq || die "'jq' was not found. Run 'omarchy update' and try again."
  backend=$(omarchy-default-dictation 2>/dev/null || true)
  if [[ -n $backend && $backend != superwhisper ]]; then
    read -rp "  This machine uses '$backend' for dictation. Switch to Superwhisper? [y/N] " answer
    [[ $answer == [yY]* ]] && backend=""
  fi
  if [[ -z $backend ]] || { [[ $backend == superwhisper ]] && ! has superwhisper; }; then
    has omarchy-install-dictation-superwhisper ||
      die "Omarchy's Superwhisper installer is missing. Run 'omarchy update' and try again."
    echo "  Installing Superwhisper (this may ask for your password)..."
    set_saved ran_installer yes
    omarchy-install-dictation-superwhisper --background
    backend=$(omarchy-default-dictation 2>/dev/null || true)
  fi
  [[ -n $backend ]] || die "no dictation app is set up."
  start_cmd="omarchy-dictation start"
  stop_cmd="omarchy-dictation stop"
elif has voxtype || has omarchy-voxtype-install; then
  # Omarchy 4.0: Voxtype only.
  if ! has voxtype; then
    echo "  Installing Voxtype (this may ask for your password)..."
    set_saved ran_installer yes
    omarchy-voxtype-install || true
    has voxtype || die "Voxtype was not installed."
  fi
  backend=voxtype
  start_cmd="voxtype record start"
  stop_cmd="voxtype record stop"
fi
if [[ -n $backend ]]; then
  ok "dictation app: $backend"
else
  warn "no dictation app was found, so the Microphone key does nothing."
  warn "Run 'omarchy update', then run this script twice."
fi

# --- microphone --------------------------------------------------------------

say "3/4  Selecting the keyboard's microphone"
mic=""
if [[ -n $backend ]]; then
  for _ in {1..10}; do
    mic=$(find_mic)
    [[ -n $mic ]] && break
    sleep 1
  done
fi
if [[ -z $backend ]]; then
  ok "skipped, no dictation app"
elif [[ -z $mic ]]; then
  warn "its microphone did not appear. Replug the keyboard and run this again."
elif [[ $backend == superwhisper ]]; then
  if superwhisper audio select "$mic" >/dev/null; then
    ok "Superwhisper now listens to the keyboard's microphone"
  else
    warn "could not select it. Choose 'USB Composite Device' in Superwhisper's settings."
  fi
elif [[ $backend == voxtype ]]; then
  set_saved voxtype_changed yes
  if set_voxtype_device "$mic"; then
    ok "Voxtype now listens to the keyboard's microphone"
  else
    warn "could not select it. Set device = \"$mic\" under [audio] in $voxtype_conf"
  fi
else
  warn "choose the microphone 'USB Composite Device' in $backend's own settings."
fi

# --- shortcuts ---------------------------------------------------------------

say "4/4  Adding the key shortcuts"
before=$(config_errors)

undo_and_stop() {
  warn "$1 Undoing everything."
  uninstall
  die "the keyboard was not set up. Your original settings are back."
}

backup="$bindings.bak.$(date +%s)"
cp "$bindings" "$backup"
cat > "$module" <<'LUA'
-- Vibe coding mini keyboard (Jieli USB, 4 keys: Microphone, Yes, No, Yes Always).
-- Written by the vibe-keyboard install.sh; running that again removes this file.
-- Every bind here is limited to that device, so the same shortcuts on the main
-- keyboard (Ctrl+Shift+V paste, Backspace, Ctrl+Enter) are untouched.
-- The Yes key already sends Enter and needs no bind.
local mini = {
  inclusive = true,
  list = {
    "jieli-technology-usb-composite-device-keyboard",
    "jieli-technology-usb-composite-device-keyboard-1",
  },
}

local dictation_start = "@START@"
local dictation_stop = "@STOP@"

local function send_key(mods, key)
  hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))
  hl.timer(function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
  end, { timeout = 50, type = "oneshot" })
end

local function in_terminal()
  local window = hl.get_active_window()
  for _, tag in ipairs(window and window.tags or {}) do
    if tag:gsub("%*$", "") == "terminal" then
      return true
    end
  end
  return false
end

-- Microphone (sends Ctrl+Shift+V): hold to talk, release to insert the text.
if dictation_start ~= "" then
  if o.bind_hold then
    o.bind_hold("CTRL + SHIFT + V", "Mini keyboard: start dictation", dictation_start,
      "Mini keyboard: stop dictation", dictation_stop, { device = mini })
  else
    -- Omarchy before 4.5 has no o.bind_hold. The release half ignores mods so
    -- it still fires when Ctrl or Shift comes up before V.
    local held = false
    o.bind("CTRL + SHIFT + V", "Mini keyboard: start dictation", function()
      held = true
      hl.exec_cmd(dictation_start)
    end, { device = mini })
    o.bind("CTRL + SHIFT + V", "Mini keyboard: stop dictation", function()
      if held then
        held = false
        hl.exec_cmd(dictation_stop)
      end
    end, { device = mini, release = true, transparent = true, ignore_mods = true, non_consuming = true })
  end
end

-- No (sends Backspace): Escape, which declines a Claude Code prompt.
o.bind("BACKSPACE", "Mini keyboard: No", function()
  send_key("", "Escape")
end, { device = mini })

-- Yes Always (sends Ctrl+Enter): option 2 in a Claude Code permission prompt,
-- "Yes, and don't ask again". Outside terminals it stays Ctrl+Enter.
o.bind("CTRL + RETURN", "Mini keyboard: Yes Always", function()
  if in_terminal() then
    send_key("", "2")
  else
    send_key("CTRL", "Return")
  end
end, { device = mini })
LUA
sed -i "s|@START@|$start_cmd|; s|@STOP@|$stop_cmd|" "$module"

remove_require
# Start on a new line if the file doesn't end in one.
[[ -z $(tail -c1 "$bindings") ]] || echo >> "$bindings"
echo "$require_line" >> "$bindings"

reload
sleep 1
after=$(config_errors)
if [[ -n $after && $after != "$before" ]]; then
  printf '%s\n' "$after" >&2
  undo_and_stop "Hyprland rejected the shortcuts."
fi
ok "shortcuts added (backup: $backup)"

say "Done. Try it:"
cat <<'END'
  Click in a text box, hold Microphone, say something, and let go.
  The text should appear. Yes sends it.

  No is Escape, and Yes Always picks "Yes, and don't ask again" in a
  Claude Code permission prompt.
END
if [[ $backend == superwhisper ]]; then
  cat <<'END'

  Superwhisper's default Cloud mode sends your speech over the internet.
  To see or change the mode, run: superwhisper settings
END
fi
cat <<'END'

  To remove the keyboard and restore your original settings, run this
  script again.
END
