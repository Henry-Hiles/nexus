#!/usr/bin/env bash
# Replaces a file in the package registry's nightly release, from a Forgejo
# workflow with enable-openid-connect, e.g. scripts/publish_nightly.sh Nexus.ipa nexus.ipa
set -euo pipefail

file=${1:?usage: $0 <file> <name>}
name=${2:?usage: $0 <file> <name>}

# Authenticates through an authorized integration, rather than a long-lived token
audience=u:1:0116e3ec-58b5-443f-81f7-6f23582fbd21
token=$(curl -sS --fail -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
    "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=$audience" | sed -n 's/.*"value":"\([^"]*\)".*/\1/p')
echo "::add-mask::$token"

url="$GITHUB_SERVER_URL/api/packages/$GITHUB_REPOSITORY_OWNER/generic/nexus/nightly/$name"
curl -sS -X DELETE -H "Authorization: bearer $token" "$url"
curl -sS --fail-with-body -X PUT -H "Authorization: bearer $token" --upload-file "$file" "$url"
