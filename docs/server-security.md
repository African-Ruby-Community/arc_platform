# Server security checklist

The server runs more than one app. If one is broken into, these keep the damage there. Check them when setting up a server, and every few months.

## Keep the apps apart
- [ ] Each app has its **own system user**, and Passenger runs it as that user (`passenger_user` in its Nginx config).
- [ ] Other users can't read an app's folder, and above all its `shared/config` and `.env` files (`chmod 750` on folders, `640` on files).
- [ ] Each app has its **own PostgreSQL user**, which owns only its databases, and isn't a superuser. From one app's user, connecting to the other app's database is refused.
- [ ] PostgreSQL and Redis listen on `localhost` only. If the apps share Redis, each has its own database number and password.
- [ ] Each app has its own keys for DigitalOcean Spaces, Brevo and Sentry, limited to what it needs.

## Access
- [ ] SSH with keys only: `PasswordAuthentication no` and `PermitRootLogin no`. People have their own key, removed when they leave.
- [ ] The firewall lets in only ports 22, 80 and 443.
- [ ] Security updates install by themselves (`unattended-upgrades`).
- [ ] Two-factor login is on for GitHub, DigitalOcean, Brevo, Sentry and the domain registrar.

## Data
- [ ] The database is backed up every day, encrypted, and off the server.
- [ ] Someone has restored a backup in the last six months.
- [ ] Backups are deleted after a set time. They still hold details people asked us to delete.
- [ ] Server logs are kept for a limited time, and few people can read them: they contain IP addresses, and links that work without signing in.

## Accounts
- [ ] There are no sample or test accounts in production.
- [ ] Only people who need it are organization admins. Check the list when someone leaves.
