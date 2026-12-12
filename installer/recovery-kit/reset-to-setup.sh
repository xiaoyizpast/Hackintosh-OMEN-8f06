#!/bin/bash
# reset-to-setup.sh (v2 - macOS 26 Recovery compatible)
# Run in macOS Recovery (Utilities > Terminal):
#     bash /Volumes/OCRECOVERY/reset-to-setup.sh
set -u
PATH=${PATH:+$PATH:}/usr/bin:/bin:/usr/sbin:/sbin

DATA=""
while [ $# -gt 0 ]; do
  case "$1" in
    --data) DATA="${2:-}"; shift 2;;
    *) echo "Unknown option: $1"; exit 2;;
  esac
done

say()  { echo "[reset-to-setup] $*"; }
stop() { echo "[reset-to-setup] STOP: $*"; echo "[reset-to-setup] Nothing was changed."; exit 1; }

if [ -f /private/var/db/.AppleSetupDone ] && [ ! -d /System/Installation ]; then
  stop "Please run this script from macOS Recovery (Utilities > Terminal), not inside booted macOS."
fi

# 1. Discover and mount installed macOS APFS Data volume
if [ -z "$DATA" ]; then
  devs=$(diskutil apfs list 2>/dev/null | sed -n 's/.*APFS Volume Disk (Role): *\(disk[0-9]*s[0-9]*\) (Data).*/\1/p')
  [ -n "$devs" ] || stop "No macOS Data volume found via diskutil apfs list."
  found=""
  for dev in $devs; do
    mp=$(diskutil info "$dev" 2>/dev/null | sed -n 's/^ *Mount Point: *//p')
    if [ -z "$mp" ]; then
      diskutil mount "$dev" >/dev/null 2>&1
      mp=$(diskutil info "$dev" 2>/dev/null | sed -n 's/^ *Mount Point: *//p')
    fi
    case "$mp" in ''|/|/System/Volumes/*) continue;; esac
    [ -d "$mp/private/var/db" ] && found="$found
$mp"
  done
  found=$(printf '%s\n' "$found" | sed '/^$/d')
  count=$(printf '%s\n' "$found" | sed '/^$/d' | wc -l | tr -d ' ')
  [ "$count" -ge 1 ] || stop "Could not mount macOS Data volume. If FileVault is on, unlock it in Disk Utility first."
  if [ "$count" -gt 1 ]; then
    say "Multiple macOS Data volumes found:"
    printf '%s\n' "$found" | sed 's/^/    /'
    printf "[reset-to-setup] Type exact path to reset: "
    read -r pick
    printf '%s\n' "$found" | grep -qxF "$pick" || stop "\"$pick\" is not in the list."
    DATA=$pick
  else
    DATA=$found
  fi
fi

NODE="$DATA/private/var/db/dslocal/nodes/Default"
[ -d "$NODE/users" ] || stop "Not a valid macOS Data volume: $DATA"
say "Target Data volume: $DATA"

# 2. Check existing NullMoth driver & KextPolicy status (read-only)
say "Preserved driver components check:"
for p in \
  "$DATA/Library/KernelCollections/AuxiliaryKernelExtensions.kc" \
  "$DATA/Library/NullMoth" \
  "$DATA/private/var/db/SystemPolicyConfiguration/KextPolicy"; do
  if [ -e "$p" ]; then
    echo "    [OK] $p"
  else
    echo "    [WARN] Missing: $p"
  fi
done

# 3. List regular local users (UID 501..999)
users=""
for f in "$NODE"/users/*.plist; do
  [ -f "$f" ] || continue
  u=$(basename "$f" .plist)
  uid=$(/usr/libexec/PlistBuddy -c 'Print :uid:0' "$f" 2>/dev/null || dscl -f "$NODE" localhost -read "/Local/Default/Users/$u" UniqueID 2>/dev/null | awk '{print $2}')
  case "$uid" in ''|*[!0-9]*) continue;; esac
  if [ "$uid" -ge 501 ] && [ "$uid" -lt 1000 ]; then
    users="$users
$u:$uid"
  fi
done
users=$(printf '%s\n' "$users" | sed '/^$/d')

SHORT=""
if [ -n "$users" ]; then
  say "Regular local account(s) found:"
  printf '%s\n' "$users" | sed 's/^/    /'
  ucount=$(printf '%s\n' "$users" | wc -l | tr -d ' ')
  if [ "$ucount" = 1 ]; then
    def_u=$(printf '%s\n' "$users" | cut -d: -f1)
    printf "[reset-to-setup] Delete temporary account \"%s\"? (Enter = %s, or type 'skip' to keep): " "$def_u" "$def_u"
    read -r ans
    if [ -z "$ans" ]; then
      SHORT=$def_u
    elif [ "$ans" != "skip" ]; then
      SHORT=$ans
    fi
  else
    printf "[reset-to-setup] Type short name to delete (or 'skip' to keep all accounts): "
    read -r ans
    [ "$ans" = "skip" ] || SHORT=$ans
  fi
else
  say "No UID 501..999 local account found; will only clear SetupDone and autologin."
fi

uid=""
if [ -n "$SHORT" ]; then
  case "$SHORT" in root|daemon|nobody|admin|staff|wheel|guest|_*) stop "Refusing to delete system account \"$SHORT\".";; esac
  [ -f "$NODE/users/$SHORT.plist" ] || stop "Account \"$SHORT\" does not exist in $NODE/users."
  uid=$(/usr/libexec/PlistBuddy -c 'Print :uid:0' "$NODE/users/$SHORT.plist" 2>/dev/null || dscl -f "$NODE" localhost -read "/Local/Default/Users/$SHORT" UniqueID 2>/dev/null | awk '{print $2}')
  case "$uid" in ''|*[!0-9]*) stop "Invalid UID for $SHORT.";; esac
  [ "$uid" -ge 501 ] && [ "$uid" -lt 1000 ] || stop "Refusing to delete UID $uid (outside 501..999)."
fi

# 4. Final confirmation (accepts YES / yes / y)
echo
say "Planned actions on $DATA:"
if [ -n "$SHORT" ]; then
  echo "  - Delete local user '$SHORT' (UID $uid) & remove from admin group"
  echo "  - Delete home folder: $DATA/Users/$SHORT"
fi
echo "  - Remove .AppleSetupDone, kcpassword, .nullmoth-autologin, autoLoginUser"
echo "  - Keep NullMoth driver, AuxiliaryKernelExtensions.kc, and KextPolicy untouched"
printf "[reset-to-setup] Type yes/YES to proceed: "
read -r confirm
case "$confirm" in
  yes|YES|y|Y) ;;
  *) stop "Cancelled by user.";;
esac

# 5. Execute reset (dscl with direct offline plist fallback for macOS 26 Recovery)
if [ -n "$SHORT" ]; then
  if ! dscl -f "$NODE" localhost -delete "/Local/Default/Users/$SHORT" 2>/dev/null; then
    say "dscl -delete refused in Recovery; removing offline plist directly..."
    rm -f "$NODE/users/$SHORT.plist" || stop "Failed to remove $NODE/users/$SHORT.plist"
  fi
  [ ! -e "$NODE/users/$SHORT.plist" ] || rm -f "$NODE/users/$SHORT.plist"

  dscl -f "$NODE" localhost -delete /Local/Default/Groups/admin GroupMembership "$SHORT" 2>/dev/null || true
  ADMIN_PLIST="$NODE/groups/admin.plist"
  if [ -f "$ADMIN_PLIST" ] && [ -x /usr/libexec/PlistBuddy ]; then
    i=0
    while val=$(/usr/libexec/PlistBuddy -c "Print :users:$i" "$ADMIN_PLIST" 2>/dev/null); do
      if [ "$val" = "$SHORT" ]; then
        /usr/libexec/PlistBuddy -c "Delete :users:$i" "$ADMIN_PLIST" 2>/dev/null || break
      else
        i=$((i + 1))
      fi
    done
  fi

  if [ -d "$DATA/Users/$SHORT" ]; then
    rm -rf "$DATA/Users/$SHORT" || say "WARN: could not fully remove $DATA/Users/$SHORT"
  fi
  say "[OK] Removed temporary account '$SHORT'."
fi

rm -f "$DATA/private/var/db/.AppleSetupDone" \
      "$DATA/private/etc/kcpassword" \
      "$DATA/private/var/db/.nullmoth-autologin"
defaults delete "$DATA/Library/Preferences/com.apple.loginwindow" autoLoginUser 2>/dev/null || true
say "[OK] Cleared .AppleSetupDone and temporary autologin."

sync
echo
say "DONE! Setup Assistant will launch on the next macOS boot (with NullMoth driver preserved)."
printf "[reset-to-setup] Reboot now? [y/N]: "
read -r rb
if [ "$rb" = "y" ] || [ "$rb" = "Y" ]; then
  reboot
fi
exit 0
