#!/bin/bash

# Menu functions for TrustArc CLI
# This file contains interactive menu and workflow functions

# Print consistent menu option formatting
print_menu_option() {
    local option_number="$1"
    local option_text="$2"
    printf "  ${BLUE}${BOLD}%s${NC}) %s\n" "$option_number" "$option_text"
}

# Main menu
show_main_menu() {
    print_header "TrustArc Mobile Consent SDK 1.2"

    printf "${BLUE}What would you like to do?${NC}\n\n"
    print_menu_option "1" "Integrate SDK into project"
    print_menu_option "2" "Download sample application"
    print_menu_option "3" "Clean up (remove token and config)"
    print_menu_option "4" "Exit"
    echo ""
    read -p $'\033[0;34mEnter your choice (1-4): \033[0m' main_choice

    case "$main_choice" in
        1)
            integrate_sdk
            ;;
        2)
            download_sample_menu
            ;;
        3)
            cleanup_trustarc
            ;;
        4)
            echo ""
            print_info "Configuration saved to: $CONFIG_FILE"
            print_substep "Run option 4 to clean up when you no longer need it"
            echo ""
            exit 0
            ;;
        *)
            print_error "Invalid choice"
            show_main_menu
            ;;
    esac
}

# Clean up TrustArc configuration and token
cleanup_trustarc() {
    print_header "Clean Up TrustArc Configuration"

    echo "This will remove:"
    echo ""
    print_substep "TRUSTARC_TOKEN from your shell configuration"
    print_substep "Configuration file: $CONFIG_FILE"
    print_substep "GitHub credentials we added in ~/.netrc (only our entry; deletes file if it was the only machine)"
    echo ""
    print_warning "This action cannot be undone"
    echo ""
    read -p "Are you sure you want to continue? (y/n): " confirm

    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        print_info "Cleanup cancelled"
        echo ""
        read -p "Press enter to return to main menu..."
        show_main_menu
        return
    fi

    echo ""
    print_step "Removing token from shell configuration..."

    # Remove TRUSTARC_TOKEN from all common shell startup files.
    local shell_files=(
        "$HOME/.zshrc"
        "$HOME/.bashrc"
        "$HOME/.bash_profile"
        "$HOME/.profile"
        "$HOME/.config/fish/config.fish"
    )
    local removed_shell_files=()
    local file_with_token_found=false
    local shell_rc=""

    for shell_rc in "${shell_files[@]}"; do
        [ -f "$shell_rc" ] || continue

        if grep -q "TRUSTARC_TOKEN" "$shell_rc" 2>/dev/null; then
            file_with_token_found=true
            cp "$shell_rc" "$shell_rc.trustarc-backup"
            remove_token_lines_from_shell_rc "$shell_rc"
            removed_shell_files+=("$shell_rc")
            print_success "Token removed from $shell_rc"
            print_substep "Backup created at: $shell_rc.trustarc-backup"
        fi
    done

    if [ "$file_with_token_found" = false ]; then
        print_info "No TRUSTARC_TOKEN entries found in shell startup files"
    fi

    # Remove config file
    echo ""
    print_step "Removing configuration file..."
    local config_path="$HOME/.trustarc-cli-config"
    # Older releases also left a .bak copy that still holds the token.
    rm -f "${config_path}.bak" 2>/dev/null || true
    if [ -f "$config_path" ]; then
        rm -f "$config_path"
        if [ -f "$config_path" ]; then
            print_error "Failed to remove configuration file: $config_path"
        else
            print_success "Configuration file removed: $config_path"
        fi
    else
        print_info "No configuration file found at: $config_path"
    fi

    # Clean up .netrc GitHub entry (added during setup)
    echo ""
    print_step "Cleaning .netrc GitHub credentials..."
    local netrc_file="$HOME/.netrc"

    if [ -f "$netrc_file" ]; then
        local machine_count
        machine_count=$(grep -c "^machine " "$netrc_file" 2>/dev/null || true)

        if grep -q "^machine github\\.com" "$netrc_file" 2>/dev/null; then
            if [ "$machine_count" -eq 1 ]; then
                rm -f "$netrc_file"
                if [ -f "$netrc_file" ]; then
                    print_error "Failed to remove $netrc_file"
                else
                    print_success "Removed $netrc_file (it only contained the GitHub entry)"
                fi
            else
                # Remove only the GitHub block, preserving all other machine entries.
                awk '
BEGIN {
    in_github = 0
}
/^[[:space:]]*machine[[:space:]]+github\.com([[:space:]].*)?$/ {
    in_github = 1
    next
}
/^[[:space:]]*machine[[:space:]]+/ {
    in_github = 0
}
{
    if (!in_github) print
}
' "$netrc_file" > "${netrc_file}.tmp" && mv "${netrc_file}.tmp" "$netrc_file"

                if [ ! -s "$netrc_file" ]; then
                    rm -f "$netrc_file"
                    print_substep "Removed empty $netrc_file after deleting GitHub entry"
                else
                    print_success "Removed GitHub entry from $netrc_file"
                fi
            fi
        else
            print_info "No GitHub credentials found in $netrc_file"
        fi
    else
        print_info "No .netrc file found"
    fi

    # Offer to restore previous .netrc from backup if it exists
    local netrc_backup="$netrc_file.backup"
    if [ -f "$netrc_backup" ]; then
        echo ""
        read -p "Restore previous .netrc from backup at $netrc_backup? (y/n): " restore_netrc
        if [ "$restore_netrc" = "y" ] || [ "$restore_netrc" = "Y" ]; then
            cp "$netrc_backup" "$netrc_file"
            chmod 600 "$netrc_file" 2>/dev/null || true
            print_success "Restored $netrc_file from backup"
        else
            print_info "Left backup untouched at $netrc_backup"
        fi
    fi

    echo ""
    print_success "Cleanup completed"
    echo ""
    print_divider
    echo ""
    print_warning "IMPORTANT: You MUST restart your terminal"
    echo ""
    if [ ${#removed_shell_files[@]} -gt 0 ]; then
        print_substep "The token has been removed from:"
        for shell_rc in "${removed_shell_files[@]}"; do
            print_substep "$shell_rc"
        done
    else
        print_substep "No shell file updates were needed"
    fi
    print_substep "The config file has been deleted: $config_path"
    echo ""
    print_substep "However, your CURRENT terminal session still has the token in memory"
    print_substep "Close this terminal and open a new one for changes to take effect"
    echo ""
    print_divider
    echo ""
    read -p "Press enter to exit..."
    exit 0
}

# Integrate SDK
integrate_sdk() {
    print_header "SDK Integration"

    # Step 1: Ask for project location
    read -p "Enter project path (Press Enter for current directory): " project_path
    project_path=${project_path:-.}

    # Expand ~ to home directory if present
    project_path="${project_path/#\~/$HOME}"

    # Check if directory exists
    if [ ! -d "$project_path" ]; then
        print_error "Directory does not exist: $project_path"
        echo ""
        read -p "Press enter to return to main menu..."
        show_main_menu
        return
    fi

    echo ""
    print_info "Checking git status..."

    # Step 2: Check for pending git changes
    if [ -d "$project_path/.git" ]; then
        # Check for uncommitted changes (use -C to run git in target directory without cd)
        if ! git -C "$project_path" diff-index --quiet HEAD -- 2>/dev/null; then
            echo ""
            print_error "You have uncommitted changes. Please commit or stash them before continuing."
            echo ""
            git -C "$project_path" status --short
            echo ""
            print_info "Please run one of the following:"
            echo "  cd $project_path"
            echo "  git commit -am \"Your commit message\""
            echo "  git stash"
            echo ""
            read -p "Press enter to return to main menu..."
            show_main_menu
            return
        fi

        # Check for untracked files
        if [ -n "$(git -C "$project_path" ls-files --others --exclude-standard)" ]; then
            echo ""
            print_warning "You have untracked files:"
            echo ""
            git -C "$project_path" ls-files --others --exclude-standard
            echo ""
            read -p "Do you want to continue anyway? (y/n): " continue_choice
            if [ "$continue_choice" != "y" ] && [ "$continue_choice" != "Y" ]; then
                echo ""
                read -p "Press enter to return to main menu..."
                show_main_menu
                return
            fi
        fi

        print_success "Git status is clean"
    else
        print_warning "Not a git repository. Consider initializing git for better change tracking."
        echo ""
        read -p "Do you want to continue anyway? (y/n): " continue_choice
        if [ "$continue_choice" != "y" ] && [ "$continue_choice" != "Y" ]; then
            echo ""
            read -p "Press enter to return to main menu..."
            show_main_menu
            return
        fi
    fi

    # Step 3: Detect platform
    echo ""
    print_info "Detecting platform..."

    platform=$(detect_platform "$project_path")

    if [ $? -eq 0 ]; then
        echo ""
        print_success "Platform detected: $platform"

        # Call platform-specific integration
        case "$platform" in
            ios)
                integrate_ios_sdk "$project_path"
                ;;
            android)
                integrate_android_sdk "$project_path"
                ;;
            react-native)
                integrate_react_native_sdk "$project_path"
                ;;
            flutter)
                integrate_flutter_sdk "$project_path"
                ;;
            *)
                print_error "Unknown platform: $platform"
                ;;
        esac

        echo ""
        read -p "Press enter to return to main menu..."
        show_main_menu
    else
        echo ""
        print_error "Could not detect platform type"
        print_info "Supported platforms (integration requires GitHub token with repo + read:package scopes):"
        echo "  - iOS (CocoaPods)"
        echo "  - Android"
        echo "  - React Native"
        echo "  - Flutter"
        echo ""
        read -p "Do you want to return to the main menu? (y/n): " retry

        if [ "$retry" = "y" ] || [ "$retry" = "Y" ]; then
            show_main_menu
        else
            print_info "Configuration saved to: $CONFIG_FILE"
            print_warning "You can delete this file when you no longer need it"
            exit 0
        fi
    fi
}

# Download sample application menu — Step 1: choose SDK generation (v1 / v2 / all)
download_sample_menu() {
    # Refresh persisted defaults each time this menu opens.
    load_config

    print_header "Download Sample Application"

    echo "Select SDK generation:"
    echo ""
    print_menu_option "1" "v1 - TrustArc (native banner + preference manager)"
    print_menu_option "2" "v2 - TrustArcWeb (WebView / notice-js)"
    print_menu_option "3" "ALL apps (every platform, v1 + v2)"
    print_menu_option "4" "Back to main menu"
    echo ""
    read -p $'\033[0;34mEnter your choice (1-4): \033[0m' gen_choice

    case "$gen_choice" in
        1) download_sample_platform_menu "v1" ;;
        2) download_sample_platform_menu "v2" ;;
        3) run_batch_sample_download "all" ;;
        4) show_main_menu; return ;;
        *) print_error "Invalid choice"; download_sample_menu; return ;;
    esac
}

# Step 2: choose a platform within a generation (or "All <generation> platforms").
download_sample_platform_menu() {
    local generation="$1"

    print_header "Download Sample Application"

    if [ "$generation" = "v1" ]; then
        echo "v1 - TrustArc. Select platform:"
        echo ""
        print_menu_option "1" "iOS (CocoaPods)"
        print_menu_option "2" "iOS (Swift Package Manager)"
        print_menu_option "3" "Android"
        print_menu_option "4" "React Native (Expo)"
        print_menu_option "5" "React Native (Bare Metal)"
        print_menu_option "6" "Flutter"
        print_menu_option "7" "All v1 platforms"
        print_menu_option "8" "Back"
        echo ""
        read -p $'\033[0;34mEnter your choice (1-8): \033[0m' platform_choice
        case "$platform_choice" in
            1) run_single_sample_download "ios" ;;
            2) run_single_sample_download "ios-spm" ;;
            3) run_single_sample_download "android" ;;
            4) run_single_sample_download "react-native" ;;
            5) run_single_sample_download "react-native-baremetal" ;;
            6) run_single_sample_download "flutter" ;;
            7) run_batch_sample_download "v1" ;;
            8) download_sample_menu; return ;;
            *) print_error "Invalid choice"; download_sample_platform_menu "v1"; return ;;
        esac
    else
        echo "v2 - TrustArcWeb. Select platform:"
        echo ""
        print_menu_option "1" "Android"
        print_menu_option "2" "iOS"
        print_menu_option "3" "React Native (Expo)"
        print_menu_option "4" "React Native (Bare Metal)"
        print_menu_option "5" "Flutter"
        print_menu_option "6" "All v2 platforms"
        print_menu_option "7" "Back"
        echo ""
        read -p $'\033[0;34mEnter your choice (1-7): \033[0m' platform_choice
        case "$platform_choice" in
            1) run_single_sample_download "android-v2" ;;
            2) run_single_sample_download "ios-v2" ;;
            3) run_single_sample_download "react-native-v2" ;;
            4) run_single_sample_download "react-native-baremetal-v2" ;;
            5) run_single_sample_download "flutter-v2" ;;
            6) run_batch_sample_download "v2" ;;
            7) download_sample_menu; return ;;
            *) print_error "Invalid choice"; download_sample_platform_menu "v2"; return ;;
        esac
    fi
}

# Shared: prompt for MAC domain (all flows) and website (v1 flows only).
# Sets BATCH_DOMAIN / BATCH_WEBSITE.
prompt_sample_domain_and_website() {
    local needs_website="$1"   # "yes" if any v1 app is involved

    echo ""
    if [ -n "$MAC_DOMAIN" ]; then
        read -p "Enter MAC Domain (default: $MAC_DOMAIN): " domain
        domain=${domain:-$MAC_DOMAIN}
    else
        read -p "Enter MAC Domain (default: mac_trustarc.com): " domain
        domain=${domain:-mac_trustarc.com}
    fi
    save_config "MAC_DOMAIN" "$domain"
    MAC_DOMAIN="$domain"
    BATCH_DOMAIN="$domain"

    BATCH_WEBSITE=""
    if [ "$needs_website" = "yes" ]; then
        echo ""
        if [ -n "$WEBSITE" ]; then
            read -p "Enter website to load (v1 apps only) (default: $WEBSITE): " website
            website=${website:-$WEBSITE}
        else
            read -p "Enter website to load (v1 apps only) (default: https://trustarc.com): " website
            website=${website:-https://trustarc.com}
        fi
        website=$(normalize_https_url "$website")
        save_config "WEBSITE" "$website"
        WEBSITE="$website"
        BATCH_WEBSITE="$website"
    fi
}

# Single-platform download — the original per-app flow (domain, website if v1, stream+version).
run_single_sample_download() {
    local platform="$1"
    local needs_website="yes"
    case "$platform" in
        *-v2) needs_website="no" ;;
    esac

    save_config "LAST_PLATFORM" "$platform"
    LAST_PLATFORM="$platform"

    prompt_sample_domain_and_website "$needs_website"

    # SDK stream + specific version selection for this platform.
    if ! select_sample_sdk_stream "$platform"; then
        download_sample_menu
        return
    fi

    download_sample_app "$platform" "$BATCH_DOMAIN" "$BATCH_WEBSITE" "$SAMPLE_SDK_VERSION"

    echo ""
    read -p "Press enter to return to main menu..."
    show_main_menu
}

# Batch download — every app in a scope ("v1", "v2", "all"); one stream, latest per platform.
run_batch_sample_download() {
    local scope="$1"
    local needs_website="yes"
    [ "$scope" = "v2" ] && needs_website="no"

    prompt_sample_domain_and_website "$needs_website"

    # Channel only — each platform resolves its own latest version within it.
    if ! pick_sdk_stream; then
        download_sample_menu
        return
    fi

    download_all_samples "$scope" "$BATCH_DOMAIN" "$BATCH_WEBSITE" "$PICKED_STREAM"

    echo ""
    read -p "Press enter to return to main menu..."
    show_main_menu
}
