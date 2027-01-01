# Set up the Observatory relay

**Runnable pilot** — a public GitHub commit monitor, a single Mac worker that reads a local commit ID and a personal terminal viewer. The server queues observations while the laptop sleeps. The worker never fetches, pulls, checks out, builds or launches a model. A different commit is information for you to review.

**Not implemented yet** — Swift dashboard integration, private repository monitoring, automatic checkout updates, general task submission, AI reasoning, T3 Code and Oh My Pi adapters, phone notifications and power-aware scheduling. See [DEVELOPMENT.md](DEVELOPMENT.md).

Linux tests cover the protocol. The Droplet and macOS instructions below are deployment templates for a pilot. No infrastructure is provisioned by cloning the repo.

## 1. Try it locally for free

Install Git and [Bun](https://bun.sh/docs/installation) in your account. The tested version was 1.5.0. Use a checkout containing this directory. Before merge, clone the review branch with the following command. After merge, omit the branch option.

```sh
git clone --branch feature/observatory-relay https://github.com/jostylr/project-observatory.git
cd project-observatory/relay
bun install --frozen-lockfile
bun test
umask 077
D=$(mktemp -d)
openssl rand -hex 32 > "$D/worker.token"
openssl rand -hex 32 > "$D/viewer.token"
bun server.ts "$D/state.sqlite" "$D/worker.token" "$D/viewer.token" &
SERVER_PID=$!
sleep 5
bun client.ts status http://127.0.0.1:8787 "$D/viewer.token"
bun client.ts once http://127.0.0.1:8787 "$D/worker.token" "$PWD/.."
bun client.ts status http://127.0.0.1:8787 "$D/viewer.token"
kill "$SERVER_PID"
```

Look for queued, followed by match or different. The review branch usually differs from main. If the first check is still pending, wait and repeat once and status before stopping. An idle check means there was no available comparison. The trial files remain in the temporary directory. Never reuse these trial credentials on a server.

## 2. Prepare the two Mac accounts

In System Settings → Users & Groups create a **Standard** user with short name observatory. Keep the administrative login, personal iCloud, SSH keys, signing identities and the private catalog in your own account. Use Fast User Switching to keep both sessions logged in. This is everyday account separation. It does not sandbox untrusted builds.

In the development login, install Bun for that user and check that Git works. Run xcode-select --install if the command line tools are missing. Use a fresh destination for the monitored checkout.

```sh
umask 077
mkdir -p "$HOME/Development" "$HOME/.obsrelay" "$HOME/Library/LaunchAgents"
git clone --branch main https://github.com/jostylr/project-observatory.git "$HOME/Development/project-observatory"
command -v bun
git -C "$HOME/Development/project-observatory" rev-parse HEAD
```

Use separate clones for your personal work. Avoid granting Full Disk Access or sharing a writable tool installation. The worker reads only the selected HEAD during normal operation. It does have the filesystem permissions of its user.

## 3. Prepare a dedicated Ubuntu Droplet

Assume the [Basic $6/month Droplet](https://www.digitalocean.com/pricing/droplets), 1 vCPU, 1 GiB RAM and 25 GiB disk, Ubuntu 24.04 LTS x86-64 and key-based SSH. Keep it separate from production. Point a DNS A record such as relay.example.org to its public IPv4. Replace that example everywhere. Allow inbound TCP 80 and 443 and restrict SSH to your administrative network. Leave port 8787 private. Permit outbound HTTPS and DNS.

Use an administrative SSH session on the new machine. The commands below assume a root shell, a new service user and a fresh Caddy installation. Install [Caddy](https://caddyserver.com/docs/install#debian-ubuntu-raspbian) and Bun from their official instructions. Check the Bun version. If Bun already lives at /usr/local/bin/bun, skip its install line.

```sh
apt-get update
apt-get install -y git openssl curl unzip
bun --version
install -m 0755 "$(command -v bun)" /usr/local/bin/bun
useradd --system --home-dir /var/lib/obsrelay --shell /usr/sbin/nologin obsrelay
install -d -m 0750 -o root -g obsrelay /etc/obsrelay
umask 077
openssl rand -hex 32 > /etc/obsrelay/worker.token
openssl rand -hex 32 > /etc/obsrelay/viewer.token
chown root:obsrelay /etc/obsrelay/*.token
chmod 0640 /etc/obsrelay/*.token
umask 022
git clone --branch feature/observatory-relay https://github.com/jostylr/project-observatory.git /root/obs-source
cd /root/obs-source/relay
git rev-parse HEAD
```

After merge clone main instead. Compare the printed commit with the revision you reviewed before installing. Only the service files go into /opt. No catalog or GitHub token is needed.

```sh
install -d -m 0755 /opt/obsrelay
install -m 0644 server.ts package.json bun.lock /opt/obsrelay/
install -m 0644 observatory.service /etc/systemd/system/
cd /opt/obsrelay
/usr/local/bin/bun install --frozen-lockfile --ignore-scripts
systemd-analyze verify /etc/systemd/system/observatory.service
systemctl daemon-reload
systemctl enable --now observatory.service
systemctl status observatory.service --no-pager
curl -i http://127.0.0.1:8787/status
```

Expect HTTP 401 without a token. Add this site block to /etc/caddy/Caddyfile, using your real hostname. Keep existing sites intact.

```caddy
relay.example.org {
    reverse_proxy 127.0.0.1:8787
}
```

```sh
caddy validate --config /etc/caddy/Caddyfile
systemctl reload caddy
curl -i https://relay.example.org/status
```

Wait for DNS and certificate issuance. Verify 401 over HTTPS without disabling certificate checks. Investigate failures with journalctl -u caddy -u observatory.service -n 50. Do not log authorization headers.

## 4. Install the clients and separate credentials

Run from your **personal admin account**, inside the reviewed relay directory on your Mac. These commands assume the Droplet SSH alias obs-host connects as root with a verified host key. Substitute your own SSH destination. Never give the development account the server's administrative key. Verify the development home belongs to observatory.

```sh
umask 077
mkdir -p "$HOME/.obsrelay"
install -m 0600 client.ts "$HOME/.obsrelay/client.ts"
ssh root@obs-host 'cat /etc/obsrelay/viewer.token' > "$HOME/.obsrelay/viewer.token"
ssh root@obs-host 'cat /etc/obsrelay/worker.token' > "$HOME/.obsrelay/transfer.token"
test "$(wc -c < "$HOME/.obsrelay/transfer.token" | tr -d ' ')" = 65
```

Stop on any error. Copy the worker files as the destination user so the administrator never writes as root through a path controlled by another account.

```sh
sudo -u observatory /bin/sh -c 'umask 077; cat > /Users/observatory/.obsrelay/worker.token' < "$HOME/.obsrelay/transfer.token" &&
  rm "$HOME/.obsrelay/transfer.token"
sudo -u observatory /bin/sh -c 'umask 077; cat > /Users/observatory/.obsrelay/client.ts' < client.ts
sudo -u observatory /bin/sh -c 'umask 077; cat > /Users/observatory/.obsrelay/worker.plist' < org.observatory.worker.plist
bun "$HOME/.obsrelay/client.ts" watch https://relay.example.org "$HOME/.obsrelay/viewer.token"
```

Leave watch open. Use status instead for a single JSON snapshot. The viewer needs Bun but no Hono package. Authentication uses separate bearer tokens. Do not place them in URLs, Git, shared folders or plist contents.

## 5. Run the Mac worker

Switch to observatory. First test the foreground client.

```sh
bun "$HOME/.obsrelay/client.ts" once https://relay.example.org "$HOME/.obsrelay/worker.token" "$HOME/Development/project-observatory"
```

Then edit the copied template. Replace relay.example.org and check the absolute Bun path against command -v bun. Keep the worker script outside any repo an agent might edit.

```sh
PLIST="$HOME/Library/LaunchAgents/org.observatory.worker.plist"
cp "$HOME/.obsrelay/worker.plist" "$PLIST"
nano "$PLIST"
plutil -lint "$PLIST"
launchctl bootstrap "gui/$(id -u)" "$PLIST"
launchctl print "gui/$(id -u)/org.observatory.worker"
```

The LaunchAgent starts at login. Switch back to your personal account without logging the worker out. Check the viewer. The development account needs a login after restart. Sleep suspends work. To stay available on AC with the lid open, consider System Settings → Battery → Options → Prevent automatic sleeping on power adapter when the display is off. Leave normal battery sleep enabled.

## 6. Verify and maintain

- Within 30 seconds of a successful check-in the viewer should show online. After 75 seconds without a check-in it derives offline. A failed viewer request means coordinator status is unknown.
- GitHub is sampled at startup and every five minutes. A changed remote head creates a read-only probe. Sleep through an update and check for a queued comparison after wake. A missed report becomes eligible for a fresh probe after 90 seconds. Intermediate waiting heads can be skipped.
- A different result only compares commits. It does not establish ahead or behind. Review changes manually. Even if you update the checkout, the previous sample remains until the next new remote head. Check the timestamp. The server stores commit IDs and operational metadata, including the local HEAD. Use a dedicated public checkout.
- Check ~/.obsrelay/error.log and worker.log in the development login. Inspect journalctl -u observatory.service on Linux. A 401 suggests the wrong token or role. A 409 indicates an expired or replaced assignment. Check the GitHub error field before assuming the latest poll succeeded.
- For rotation replace the relevant token on the server with a fresh 32-byte hex value, preserve root:obsrelay ownership and mode 0640, restart the service and securely repeat the matching client transfer. Restart that client. Keep SQLite and its sidecar files private in /var/lib/obsrelay. Stop the service before copying the directory for backup.
- To stop the worker run the commands below in its login. Stop watch with Control-C. On Linux run systemctl disable --now observatory.service and remove the Caddy site, validate and reload. Retain any needed backups before destroying a Droplet. Powering it off alone does not end allocation.

```sh
PLIST="$HOME/Library/LaunchAgents/org.observatory.worker.plist"
launchctl bootout "gui/$(id -u)" "$PLIST"
mv "$PLIST" "$HOME/.obsrelay/disabled.plist"
```

## Later, after implementation

Replace watch with the personal Swift status view. Enroll a scoped project and authorize a disposable assignment. Direct a worker thread through T3 Code and try Oh My Pi as the tool-using agent with a cloud model. No such integration is active in this pilot. See the [development checklist](DEVELOPMENT.md) before introducing repository writes or secrets.
