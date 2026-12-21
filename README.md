# elofyra

## Server Backups

Run

```zsh
sudo crontab -e
```

and add the following lines.

```zsh
# Backup the server on Sundays at 2:00 AM. Using flock prevents multiple backups from
# running at the same time. Also discard the output, otherwise cron tries to email it.
0 2 * * 0  flock -n /run/elofyra-backup.lock /home/eloquent/elofyra/scripts/backup_server.sh >/dev/null 2>&1
```

Validate the cron was added & the timezone is correct.

```zsh
sudo crontab -l
timedatectl
```

## Networking

### Firewall

```zsh
sudo ufw default deny incoming
sudo ufw default allow outgoing

# LAN only
sudo ufw allow from <LAN_SUBNET> to any app OpenSSH
sudo ufw allow from <LAN_SUBNET> to any app Samba

# tailscale
sudo ufw allow 41641/udp comment 'tailscale direct connections'
sudo ufw allow in on tailscale0 to any port 22 proto tcp comment 'ssh via tailscale' # optional

sudo ufw enable
sudo ufw status verbose
```

Ports published through docker bypass ufw, so there are no rules for 80/443 which are used by Caddy. Only the Caddy container publishes ports, all other containers are only reachable over the `elofyra` docker network. Also, port forwarding and UPnP should be disabled for the router.

### Tailscale

Configure a [subnet router](https://tailscale.com/docs/features/subnet-routers/how-to/setup) for tailscale.

```zsh
echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/99-tailscale.conf
sudo sysctl -p /etc/sysctl.d/99-tailscale.conf
sudo tailscale up --advertise-routes=<SERVER_STATIC_IP>/32
```

Then go to the tailscale console, and approve the subnet route for this machine.

Finally, add the following access policies.

```json
// let my own devices reach each other. this allows
// traffic to reach tailscale's IP
{
 "src": ["autogroup:member"],
 "dst": ["autogroup:self"],
 "ip":  ["*"],
}

// let devices reach web ports on the server
{
 "src": ["autogroup:member"],
 "dst": ["<SERVER_STATIC_IP>/32"],
 "ip":  ["443", "80"],
}
```

### DNS

Add an A record for `*.example.com` that routes to `<SERVER_STATIC_IP>`
