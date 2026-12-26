#!/bin/bash
# The short bundle version stays numeric. Package and tag names include the channel.
read_version() {
  local plist=$1
  version=$(plutil -extract CFBundleShortVersionString raw -o - "$plist")
  build=$(plutil -extract CFBundleVersion raw -o - "$plist")
  [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[0-9]+$ ]] || return 1
  channel=
  label=$version
  if plutil -extract FullBleedPrerelease xml1 -o - "$plist" >/dev/null 2>&1; then
    channel=$(plutil -extract FullBleedPrerelease raw -o - "$plist")
    [[ $channel =~ ^beta\.[1-9][0-9]*$ ]] || return 1
    label="$version Beta ${channel#beta.}"
  fi
  release_id="$version${channel:+-$channel}"
}
