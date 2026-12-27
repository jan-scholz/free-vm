# free-vm

Click Sprint, a small high score game (FastAPI + plain JavaScript + SQLite), running
in Docker on a Google Cloud free-tier VM behind Cloudflare.

```
visitor ──IPv4/IPv6──▶ Cloudflare ──IPv6──▶ e2-micro VM (Docker, port 443)
```

In this README, `app.example.com` stands for your own subdomain.

## Setup

You need `gcloud` (logged in), `uv`, Docker, a Google Cloud project with a billing
account linked, and a network with IPv6 (for SSH and deploys).

The scripts use your current `gcloud` account and project, so check them first
(`gcloud config list`) and change them with `gcloud init` if needed:

```sh
make setup    # create or update the VM and install Docker
make deploy   # test, build, copy to the VM, restart
```

In Cloudflare (manual):

1. Add a proxied `AAAA` record for the subdomain, pointing to the address that
   `make setup` prints.
2. Add a Configuration Rule for that hostname with SSL set to **Full**.

## Commands

| Command       | What it does                                       |
|---------------|----------------------------------------------------|
| `make run`    | Run the app locally at <http://localhost:8000>     |
| `make test`   | Run the tests                                      |
| `make deploy` | Deploy the app                                     |
| `make ssh`    | Log in to the VM                                   |
| `make verify` | Check that the VM still has free-tier settings     |
| `make stop`   | Stop the VM (site goes offline, data is kept)      |
| `make start`  | Start it again; the app restarts by itself         |
| `make destroy`| Delete the VM, disk, address and network           |
| `make status` | Reachability, usage and cost factors               |
| `make bill`   | Show this month's charges                          |

To let `make status` check your public site, create `local.mk` (ignored by git):

```make
SITE_URL=https://app.example.com
```

## Costs

Prices in USD, checked December 2026. They can change.

| Component | Cost |
|---|---|
| `e2-micro` VM in `us-west1`, `us-central1` or `us-east1` | Free for one VM's worth of hours a month, per billing account |
| 30 GB **Standard** persistent disk | Free. Other disk types or more space cost money |
| Reserved external IPv6 address | Free (reserved IPv6 is in Preview) |
| External IPv4 address (not used) | Would be about $3.65 a month |
| Traffic into the VM, including deploys | Free |
| Traffic out to the internet (Premium tier) | 1 GiB a month free (not to China or Australia), then about $0.12 per GiB |
| Traffic out to Cloudflare | **Assume it costs money**, about $0.08 to $0.12 per GiB, possibly from the first byte |
| Firewall rules, VPC network, budget alert | Free |
| BigQuery billing export (`make bill`) | No export fee. Free within 10 GiB storage and 1 TiB of queries a month per billing account |
| Cloudflare DNS, proxy and certificate | Free plan |
| Domain name | Paid yearly to the registrar |

Traffic is the only expected charge, and it is tiny for this app. Large images or
downloads would change that.

- The budget alert (1 CAD) sends email. **It does not stop spending.**
- To see real charges, see [Seeing the bill](#seeing-the-bill).

## Seeing the bill

`make bill` shows this month's cost, credits (including free-tier discounts) and
net charge for each billed item (SKU) in the project. It reads Google's BigQuery
billing export, which you turn on once:

1. Run `make bill`. It creates the `billing_export` dataset and prints a console
   link.
2. There, under **BigQuery export → Standard usage cost**, click **Enable** and
   choose your project and that dataset.
3. Wait a few hours for the first data.

The data can lag by a day or more, so it is not an alarm. The console's
**Billing → Reports** page shows charges without any export.

### What the export costs

Nothing for the export itself. BigQuery charges for storing and querying the
data, within a free allowance shared by everything on the billing account:

| | Free each month | Beyond that (USD) | This project |
|---|---|---|---|
| Storage | 10 GiB | about $0.02 per GiB a month | likely a few MB |
| Queries | 1 TiB | $6.25 per TiB | at least 10 MB per `make bill` |

That is about 100,000 runs of `make bill` a month for free. The script also
refuses any query that would process more than 1 GB.

## Unexpected costs

1. `make stop`: ends traffic and VM hours. The disk and address stay.
2. `make destroy`: deletes what `make setup` created, **including the scores**.
   Then remove the DNS record and rules in Cloudflare. The budget and billing
   dataset are kept.
3. Last resort: `gcloud billing projects unlink PROJECT_ID`. Google may delete
   resources.

Run `make start` before `make setup` or `make deploy` on a stopped VM.
To save the scores first:

```sh
./ssh.sh --command=true
./ssh.sh --command='sudo cat /var/lib/docker/volumes/appdata/_data/scores.db' > scores.db
```

## Limits and quirks

- **IPv6 only:** the VM cannot reach IPv4-only sites such as GitHub.
- **SSH:** port 22 is open only to the IPv6 range you last ran `make ssh`,
  `make setup` or `make deploy` from.
- **Web:** ports 80 and 443 accept Cloudflare only. Nothing listens on port 80, so
  plain `http://` returns error 521 unless Cloudflare redirects it to HTTPS.
- **Certificate:** self-signed. For SSL mode **Full (strict)**, replace
  `/etc/certs/origin.pem` and `origin.key` on the VM with a Cloudflare origin
  certificate and redeploy.
- **Caching:** JavaScript and CSS changes can take up to 4 hours to show. Purge the
  Cloudflare cache to speed this up.
- **Data:** scores live in the `appdata` Docker volume. There are no backups.
- **Cheating:** anyone can submit a made-up score.
