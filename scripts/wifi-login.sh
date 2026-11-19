#!/bin/bash

# Runs both from fish (as the user) and from the NetworkManager dispatcher
# (as root, where $HOME is /). So the dotfiles dir is hardcoded, not taken from $HOME.
DOTFILES="/home/daya/.dotfiles"

# Credentials come from $DOTFILES/.env (untracked)
if [ ! -r "$DOTFILES/.env" ]; then
    echo "✗ Missing credentials file: $DOTFILES/.env"
    exit 1
fi
set -a
. "$DOTFILES/.env"
set +a
USERID="$WIFI_USER"
PASSWORD="$WIFI_PASS"

if [ -z "$USERID" ] || [ -z "$PASSWORD" ]; then
    echo "✗ WIFI_USER / WIFI_PASS not set in $DOTFILES/.env"
    exit 1
fi

response=$(curl -s -X POST "http://phc.prontonetworks.com/cgi-bin/authlogin?URI=http://example.com" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  --data "userId=$USERID&password=$PASSWORD&serviceName=ProntoAuthentication")

# Same checks as config/fish/functions/connect.fish
if echo "$response" | grep -qi 'meta http-equiv="refresh"'; then
    echo "✓ Already connected (session active)"
    exit 0

elif echo "$response" | grep -q "Access Granted"; then
    echo "✓ WiFi login successful"
    exit 0

elif echo "$response" | grep -qi "check your username and password"; then
    echo "✗ Invalid credentials"
    exit 1

else
    echo "⚠ Unknown response"
    echo "$response" | head -n 10
    exit 2
fi
