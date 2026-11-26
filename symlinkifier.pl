#! /usr/bin/perl
use strict;
use warnings;
use File::Basename qw(dirname);
use File::Path qw(make_path);

my $home = $ENV{HOME};
my $dotfiles = "$home/dotfiles";
my $stamp = do {
    my ($sec, $min, $hour, $mday, $mon, $year) = localtime;
    sprintf('%04d%02d%02d%02d%02d%02d', $year + 1900, $mon + 1, $mday, $hour, $min, $sec);
};

sub symlink_path {
    my ($source, $target) = @_;

    if (!-e $source) {
        print "$source does not exist\n";
        return;
    }

    make_path(dirname($target));

    if (-l $target) {
        unlink $target or die "failed to remove $target: $!";
    } elsif (-e $target) {
        my $backup = "$target.bak.$stamp";
        rename $target, $backup or die "failed to backup $target to $backup: $!";
        print "backed up $target to $backup\n";
    }

    symlink $source, $target or die "failed to link $target -> $source: $!";
}

# Config that resides in the home folder.
for my $file (qw(.tmux.conf .vimrc .zshrc .gitconfig)) {
    symlink_path("$dotfiles/$file", "$home/$file");
}

# Config directories under ~/.config.
for my $name (qw(i3 sway kanshi waybar wofi xdg-desktop-portal swaylock alacritty kitty mako opencode direnv hypr)) {
    symlink_path("$dotfiles/$name", "$home/.config/$name");
}

# Claude Code global config: link individual files only, not ~/.claude.
symlink_path("$dotfiles/claude/settings.json", "$home/.claude/settings.json");
symlink_path("$dotfiles/claude/statusline-command.sh", "$home/.claude/statusline-command.sh");
# Skills dir: link the whole dir so any skill dropped in the repo appears.
symlink_path("$dotfiles/claude/skills", "$home/.claude/skills");

# User systemd drop-ins (obex.service.d disables the PBAP server; see
# docs/bluetooth-reliability-vs-phone.md).
symlink_path("$dotfiles/systemd/user/obex.service.d", "$home/.config/systemd/user/obex.service.d");

# Notify on external display connect/disconnect (DP on the non-Thunderbolt
# USB-C port can take ~10s to come up).
symlink_path("$dotfiles/systemd/user/display-notify.service", "$home/.config/systemd/user/display-notify.service");

# Weekly cargo-sweep of Rust build dirs, and an hourly warning when / runs low.
# Incremental caches in impero's target dirs once filled the disk.
for my $unit (qw(cargo-sweep.service cargo-sweep.timer disk-space-warning.service disk-space-warning.timer)) {
    symlink_path("$dotfiles/systemd/user/$unit", "$home/.config/systemd/user/$unit");
}

# Desktop entry overrides. Same basename as the system one wins, since
# ~/.local/share/applications is searched before XDG_DATA_DIRS. Spotify is
# CEF, not Electron, so ELECTRON_OZONE_PLATFORM_HINT doesn't reach it.
symlink_path("$dotfiles/applications/spotify_spotify.desktop", "$home/.local/share/applications/spotify_spotify.desktop");
# Chromium only auto-selects libsecret on desktops it recognises; sway gets the
# plaintext basic_text store, so Claude can't persist its login. No
# X-Claude-Generated=true line, or the app overwrites this on every launch.
symlink_path("$dotfiles/applications/com.anthropic.Claude.desktop", "$home/.local/share/applications/com.anthropic.Claude.desktop");

# herdr: the config file only; ~/.config/herdr also holds sockets and session state.
symlink_path("$dotfiles/herdr/config.toml", "$home/.config/herdr/config.toml");

# Neovim v2 config.
symlink_path("$dotfiles/nvim_v2", "$home/.config/nvim");

# Custom for visual code
## this crashes if visual code isnt installed
#symlink_path("$dotfiles/settings.json", "$home/.config/Code/User/settings.json");
