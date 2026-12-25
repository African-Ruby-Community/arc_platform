# Africa Ruby Community (ARC) Platform

[![Arc Platform CI Workflow](https://github.com/African-Ruby-Community/arc_platform/actions/workflows/ci.yml/badge.svg)](https://github.com/African-Ruby-Community/arc_platform/actions/workflows/ci.yml)
![Ruby](https://img.shields.io/badge/Ruby-3.4.13-red?logo=ruby)
![Rails](https://img.shields.io/badge/Rails-8.1.4.1-blue?logo=rubyonrails)

## Introduction
The Africa Ruby Community (ARC) Platform is a project aimed at creating a hub for Ruby language enthusiasts in Africa. This platform facilitates connection, knowledge sharing, collaboration on projects, and staying updated with the latest Ruby community developments. Whether you're a seasoned developer or a beginner, this platform offers tailored resources for different countries and cities, merchandise, meetup information, and details about online workshops and webinars.

- **RubyConf Africa:** [RubyConf Africa](https://rubyconf.africa)
- **Merch Store:** [ARC Merch Store](https://shop.rubycommunity.africa)
- **Project Design:** [ARC Platform Design](https://still-snowflake-8822.animaapp.io/)
- **Database Design:** [ARC Database Design](https://dbdiagram.io/d/62afab7c9921fe2a96397c1e)

*Note: This project is open source, and contributions are encouraged.*

## Tech Stack

* Ruby 3.4.13 (`.ruby-version` / `.tool-versions` is the source of truth for the Ruby version)
* Rails 8.1
* PostgreSQL
* Tailwind CSS (`tailwindcss-rails`)
* DaisyUI
* Turbo
* Stimulus
* esbuild (JavaScript bundling)

## Application Setup

### Dev Containers

#### Prerequisites
- Docker Desktop
- VS Code with Dev Containers extension

#### Setup
1. Open project in VS Code
2. Click green "><" icon in bottom-left corner
3. Select "Reopen in Container"

## First Run
- Initial build may take several minutes
- All dependencies will be installed automatically

## Running Rails
```bash
bundle exec rails server -b 0.0.0.0
```
Access app at `http://localhost:3000`

- To follow along, watch this youtube tutorial on how to set up the application step by step on WSL.

[![Application Setup](https://img.youtube.com/vi/-mz76HidnGA/0.jpg)](https://www.youtube.com/watch?v=-mz76HidnGA)

- [Old README](./README.md): `rvm` and `rvenv` users

## Step 1: Install Prerequisites

### Installing ASDF


[ASDF](https://asdf-vm.com/) is a tool capable of managing all runtimes locally. Follow the instructions for installation, especially for Windows WSL users.

Install dependencies for compiling Ruby:

* macOS: Install Homebrew
 
```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

* Ubuntu/ Windows WSL

```sh
sudo apt-get update
sudo apt-get install git-core zlib1g-dev build-essential libssl-dev libreadline-dev libyaml-dev libsqlite3-dev sqlite3 libxml2-dev libxslt1-dev libcurl4-openssl-dev software-properties-common libffi-dev
```

2. Installing ASDF version manager

```sh
cd
git clone https://github.com/excid3/asdf.git ~/.asdf
echo '. "$HOME/.asdf/asdf.sh"' >> ~/.zshrc
echo '. "$HOME/.asdf/completions/asdf.bash"' >> ~/.zshrc
echo 'legacy_version_file = yes' >> ~/.asdfrc
exec $SHELL
```

#### Installing Ruby via ASDF
Install ASDF plugins.

```sh
asdf plugin add ruby
asdf plugin add nodejs
```

Install Ruby and set the default version by running the following commands:

```sh
asdf install ruby 3.4.13

# Set the default Ruby version
asdf global ruby 3.4.13

# Update to the latest Rubygems version
gem update --system
```

Install foreman gem

```shell
gem install foreman
```

Confirm the default Ruby version matches the version you just installed.

```sh
which ruby
#=> /Users/username/.asdf/shims/ruby
ruby -v
#=> 3.4.13
```

#### Installing Node.js and Yarn

Node.js is required for JavaScript bundling with **esbuild**. Tailwind CSS is managed separately by **`tailwindcss-rails`**.

```sh
asdf install nodejs 22.23.2
asdf global nodejs 22.23.2

which node
#=> /Users/username/.asdf/shims/node

node -v
#=> 22.23.2
```

To switch to a different Ruby or Node version for this project:

```sh
asdf local ruby <ruby version>      # e.g. 3.4.13
asdf local nodejs <nodejs version>  # e.g. 22.23.2
```


### Step 2: Create a Fork & Branch

1. Create a fork of this repository from the main branch.
2. Select an issue to work on from the main repository.
3. Create a branch named after the selected issue from the main branch.

*Note: Keep your fork in sync with the main repository, and make all changes on this branch.*

### Step 3: Clone & Install Dependencies

```sh
$ git clone <link to your forked repo>
$ cd <path to your cloned repo>
$ bundle install
```

### Step 4: Setup the Database

```sh
$ rails db:create
$ rails db:migrate
```

### Step 5: Install Yarn Dependencies

```sh
$ yarn install
```

This installs JavaScript dependencies. Tailwind CSS is compiled by `tailwindcss-rails` and is started automatically by `./bin/dev` in development.

### Step 6: Start Server

```sh
$ ./bin/dev
```

> Clear cache: `rails assets:clobber` the yarn build

### Step 7: Creating a Pull Request

1. Make changes locally on your branch.
2. Push your changes to your branch on GitHub.
3. Create a pull request to the main branch of the main repository.

### Step 8: Merging

Once your changes are reviewed, they will be merged into the main branch.

## Background jobs

Production runs background jobs with [Solid Queue](https://github.com/rails/solid_queue), stored in the app's own database. Scheduled jobs are listed in `config/recurring.yml`. In development, jobs run inside the Rails process, and nothing is scheduled.

With Kamal, jobs run inside the web server (`SOLID_QUEUE_IN_PUMA` in `config/deploy.yml`), so there's nothing to set up. **Without them, guests aren't invited to create an account and their details aren't deleted after events, and withdrawn or rejected speakers' photos aren't deleted either.**

## Deploying

The site is deployed with [Kamal](https://kamal-deploy.org), set up in `config/deploy.yml`. You need Docker, SSH access to the server, and:

- Kamal: `gem install kamal`. It isn't in the Gemfile, because it needs an older `net-ssh` than Capistrano does.
- `config/credentials/production.key` and `config/credentials/production_database.key` (the database password). Neither is in git: ask a maintainer.
- The server's address: `export DEPLOY_SERVER_IP=...`

Kamal deploys what's committed on the branch you're on:

```sh
git switch main && git pull
kamal deploy
```

- **Go back to the previous version:** `kamal app containers` lists them, then `kamal rollback <version>`. This doesn't undo database migrations.
- **Rails console:** `kamal console`
- **Logs:** `kamal logs`

Postgres is installed on the server itself, not in a container.

## Tickets from the ticketing site

Tickets for paid events are sold on [tickets.rubyconf.africa](https://github.com/NewtonMutugi/arc-ticketing-system), which tells this site about them at `POST /webhooks/ticketing`. The format is a contract between the two sites: see [#234](https://github.com/African-Ruby-Community/arc_platform/issues/234) before changing it.

- **Secret:** both sites need the same one. Make it with `openssl rand -hex 32 > config/credentials/ticketing_webhook.key` (not in git), share it privately, never in an issue, a chat or a commit, and deploy. The ticketing site keeps it as `ARC_TICKETING_WEBHOOK_SECRET`. Without it, the webhook replies `503`. Whoever deploys needs this file: deploying without it turns the webhook off.
- **Changing the secret** (once a year, when someone who knew it leaves, or if it may have leaked): here, rename the file to `ticketing_webhook_previous.key`, make a new one and deploy: both work now. Then change it on the ticketing site, delete the previous one here and deploy again. If it leaked, don't keep the previous one.
- **Each event:** turn on its registration here, and enter its slug (the last part of its address) on the ticketing site. If the event is marked as paid, only tickets are accepted: the free form isn't offered.
- **Refunds:** a refunded ticket cancels its holder's registration, unless they have another ticket or had already registered here for free.
- **If a ticket is missing:** search the log for `Ticketing webhook` and the delivery's id. Organization admins can also import the ticketing site's CSV file from the event's registrations page. A ticket that fails 8 times is given up on, and deleted after a week.

## Troubleshooting
### Clearing Asset & Style Caches


```sh
rails assets:clobber
yarn build
bundle exec rails tailwindcss:build
```

## Two-step sign-in

Organization admins must use two-step sign-in, with an authenticator app. They're asked to set it up the next time they open the site. Anyone else can turn it on from their profile.

- **Someone lost their phone and backup codes:** another organization admin opens their profile and chooses "Reset two-step sign-in", after making sure it's really them asking.
- **The only organization admin is locked out:** in a console on the server, `User.find_by!(email: "...").two_factor_credential.destroy!`
- **`secret_key_base`:** the apps' keys are encrypted with it. If it changes, delete all the credentials (`TwoFactorCredential.delete_all`), and everyone sets it up again.

## Contributing

Thank you for considering contributing to the Africa Ruby Community (ARC) Platform! We welcome contributions from developers of all experience levels.

### Finding Issues to Work On

We label our issues to help contributors find ones that match their skills and experience level. Here are some labels you might find helpful:

| Difficulty Level | Description | Label |
| ----------------- | ----------- | ----- |
| Easy/ Beginner/ Novice | Issues for first-time contributors | ![DifficultyLevelEasy](https://img.shields.io/badge/DifficultyLevelEasy-green.svg?style=for-the-badge) |
| Very Easy | Simple issues for quick fixes | ![DifficultyLevelVeryEasy](https://img.shields.io/badge/DifficultyLevelVeryEasy-619B16?style=for-the-badge) |
| Average/ Normal/ Medium/ Standard/ Intermediate | Issues requiring understanding of the codebase | ![DifficultyLevelAverage](https://img.shields.io/badge/DifficultyLevelAverage-DAD22C?style=for-the-badge&color=fbca04) |
| Hard/ Expert/ Difficult | Issues needing significant time and effort | ![DifficultyLevelHard](https://img.shields.io/badge/DifficultyLevelHard-E1803C?style=for-the-badge&color=d93f0b) |
| Harder | Very challenging issues requiring advanced knowledge | ![DifficultyLevelHarder](https://img.shields.io/badge/DifficultyLevelHarder-C70039?style=for-the-badge) |

To find issues:

1. Go to the project's repository on GitHub.
2. Click on the `Issues` tab.
3. Use the search bar to filter by labels and keywords.
4. Read issue descriptions and comments for details.
5. Leave a comment if you have questions or need help.

Happy contributing!
