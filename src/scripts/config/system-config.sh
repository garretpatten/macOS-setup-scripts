#!/bin/bash

# System-wide preferences (Appearance, Dock, trackpad, menu bar, Night Shift,
# security, developer-oriented defaults, and Apple Silicon–friendly power tuning).
# Run on macOS; many changes apply after Dock / Finder / ControlCenter / SystemUIServer restart.

# shellcheck source=../utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/../utils.sh"

main() {
    if [[ "$OSTYPE" != "darwin"* ]]; then
        log_error "system-config.sh requires macOS"
        exit 1
    fi

    # --- Appearance & Interface ---
    # Dark appearance (not automatic light/dark)
    run_safe defaults write NSGlobalDomain AppleInterfaceStyle -string Dark
    run_safe defaults write NSGlobalDomain AppleInterfaceStyleSwitchesAutomatically -bool false

    # Sidebar icon size to small
    run_safe defaults write NSGlobalDomain NSTableViewDefaultSizeMode -int 1

    # Snappier UI: fewer window animations (faster feedback for dev workflows)
    run_safe defaults write NSGlobalDomain NSAutomaticWindowAnimationsEnabled -bool false
    run_safe defaults write NSGlobalDomain NSWindowResizeTime -float 0.001

    # --- Input: Keyboard & Trackpad ---
    # Natural scroll direction OFF (classic / non-natural scrolling)
    run_safe defaults write NSGlobalDomain com.apple.swipescrolldirection -bool false
    run_safe defaults -currentHost write NSGlobalDomain com.apple.swipescrolldirection -bool false

    # Maximum Key Repeat Rate & Shortest Delay
    run_safe defaults write NSGlobalDomain KeyRepeat -int 1
    run_safe defaults write NSGlobalDomain InitialKeyRepeat -int 10

    # Full keyboard access (Tab through all controls)
    run_safe defaults write NSGlobalDomain AppleKeyboardUIMode -int 3

    # Enable Three-Finger Drag
    run_safe defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadThreeFingerDrag -bool true

    # --- Security & System Hardening (single sudo session) ---
    # Exported functions do not survive sudo, so the inner shell sources
    # utils.sh itself and keeps using run_safe/log_error.
    # shellcheck disable=SC2016 # the inner script expands $UTILS_SH itself
    run_safe sudo env ERROR_LOG_FILE="$ERROR_LOG_FILE" UTILS_SH="$SCRIPTS_DIR/utils.sh" bash -c '
        # shellcheck source=/dev/null
        source "$UTILS_SH"
        run_safe /usr/libexec/ApplicationFirewall/socketfilterproxy --setglobalstate on
        run_safe /usr/libexec/ApplicationFirewall/socketfilterproxy --setstealthmode on
        run_safe defaults write /Library/Preferences/com.apple.loginwindow GuestEnabled -bool false
        # Install macOS updates automatically (matches System Settings → General → Software Update → Advanced)
        run_safe defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool true
        # Apple Silicon (M3/M4): reliable wake, keep TCP sessions alive across sleep, allow Power Nap when appropriate
        run_safe pmset -a lidwake 1
        run_safe pmset -a tcpkeepalive 1
        run_safe pmset -a powernap 1
        # Display never auto-sleeps (parity with the ubuntu idle-delay 0);
        # macs keep the screen on until the lid closes or the user sleeps.
        run_safe pmset -a displaysleep 0
    '

    # Prevent .DS_Store file creation on network or USB volumes
    run_safe defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
    run_safe defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

    # Enable automatic security-related updates
    run_safe defaults write com.apple.SoftwareUpdate AutomaticCheckEnabled -bool true
    run_safe defaults write com.apple.SoftwareUpdate CriticalUpdateInstall -bool true
    run_safe defaults write com.apple.SoftwareUpdate ConfigDataInstall -bool true

    # Disable the "Are you sure you want to open this application?" quarantine dialog
    run_safe defaults write com.apple.LaunchServices LSQuarantine -bool false

    # Disable Crash Reporter dialog
    run_safe defaults write com.apple.CrashReporter DialogType -string "none"

    # Disable "Disk not ejected properly" notification (domain is com.apple.diskarbitrationd, not com.apple.DiskArbitration.*)
    run_safe defaults write com.apple.diskarbitrationd DADisableEjectNotification -bool true

    # Require password immediately after sleep or screen saver begins
    run_safe defaults write com.apple.screensaver askForPassword -int 1
    run_safe defaults write com.apple.screensaver askForPasswordDelay -int 0

    # --- Finder & Desktop ---
    # Show all extensions, hidden files, and Path bar
    run_safe defaults write NSGlobalDomain AppleShowAllExtensions -bool true
    run_safe defaults write com.apple.finder AppleShowAllFiles -bool true
    run_safe defaults write com.apple.finder ShowPathbar -bool true
    run_safe defaults write com.apple.finder FXPreferredViewStyle -string "clmv"
    run_safe defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false
    run_safe defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"
    run_safe defaults write com.apple.finder _FXShowPosixPathInTitle -bool true

    # Fast spring-loading when hovering over folders in Finder
    run_safe defaults write NSGlobalDomain com.apple.springing.enabled -bool true
    run_safe defaults write NSGlobalDomain com.apple.springing.delay -float 0

    # Redirect screenshots and remove shadows
    ensure_directory "$HOME/Pictures/Screenshots"
    run_safe defaults write com.apple.screencapture location -string "$HOME/Pictures/Screenshots"
    run_safe defaults write com.apple.screencapture disable-shadow -bool true

    # --- Dock & Spotlight ---
    # Automatically hide, minimize to app icon, hide recents; faster show/hide animations
    run_safe defaults write com.apple.dock autohide -bool true
    run_safe defaults write com.apple.dock autohide-delay -float 0
    run_safe defaults write com.apple.dock autohide-time-modifier -float 0
    run_safe defaults write com.apple.dock minimize-to-application -bool true
    run_safe defaults write com.apple.dock show-recents -bool false
    run_safe defaults write com.apple.dock expose-animation-duration -float 0.1

    # Prioritize Spotlight categories
    run_safe defaults write com.apple.spotlight orderedItems -array \
        '{"enabled" = 1;"name" = "APPLICATIONS";}' \
        '{"enabled" = 1;"name" = "SYSTEM_SETTINGS";}' \
        '{"enabled" = 1;"name" = "DIRECTORIES";}'

    # --- Menu bar (clock format; hide battery percentage) ---
    run_safe defaults write com.apple.menuextra.clock DateFormat -string "EEE MMM d  h:mm"
    run_safe defaults write com.apple.menuextra.battery ShowPercent -bool false
    run_safe defaults write com.apple.controlcenter BatteryShowPercentage -bool false

    # --- Energy & Hardware (Night Shift + pmset already applied in sudo block above) ---
    # Night Shift: enabled, warmest strength, sunset–sunrise (Type 2)
    run_safe defaults write com.apple.CoreBrightness CBBlueLightReductionEnabled -bool true
    run_safe defaults write com.apple.CoreBrightness CBBlueLightReductionScheduleType -int 2
    run_safe defaults write com.apple.CoreBrightness CBBlueLightReductionStrength -float 1

    # --- Restart Services (ControlCenter + SystemUIServer pick up menu bar clock/battery prefs) ---
    # A missing process only means there is nothing to restart, so these
    # stay deliberately silent.
    killall Dock >/dev/null 2>&1 || true
    killall Finder >/dev/null 2>&1 || true
    killall ControlCenter >/dev/null 2>&1 || true
    killall SystemUIServer >/dev/null 2>&1 || true
    killall mds >/dev/null 2>&1 || true
}

# Only run when executed directly, so tests can source this file safely.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
