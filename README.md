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

## Set up the app on your computer

There are two ways. Pick one:

| | Good for | You install |
|---|---|---|
| [A. Dev Container](#a-dev-container) | Getting started with the fewest steps. Needs a computer with 8 GB of memory or more | Docker and VS Code |
| [B. On your own computer](#b-on-your-own-computer) | Working on the project often, or a computer with less memory | Ruby, Node.js and PostgreSQL |

For both, first [fork this repository](https://github.com/African-Ruby-Community/arc_platform/fork) on GitHub, so you have your own copy to work on.

### A. Dev Container

1. Install [Docker Desktop](https://www.docker.com/products/docker-desktop/) and [VS Code](https://code.visualstudio.com/), and start Docker Desktop. On Windows, Docker Desktop also asks you to install WSL.
2. In VS Code, install the [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension.
3. Press `F1`, choose **Dev Containers: Clone Repository in Container Volume**, and paste your fork's address.
4. Wait. The first time downloads a lot, and it installs everything and adds sample data on its own.
5. Open a terminal in VS Code, run `bin/dev`, and go to [Check that it works](#check-that-it-works).

### B. On your own computer

#### 1. Open a terminal

- **Windows:** open PowerShell and run `wsl --install`, then restart. Open **Ubuntu** from the Start menu and use it for every step below. Keep the project inside Ubuntu (`~/`), not under `/mnt/c`, where it's very slow.
- **Mac or Ubuntu:** open the Terminal app.

#### 2. Install the tools the app needs

**Windows (WSL) or Ubuntu:**

```sh
sudo apt-get update
sudo apt-get install -y build-essential git curl libssl-dev libyaml-dev zlib1g-dev libffi-dev libreadline-dev libpq-dev libvips postgresql
sudo service postgresql start
sudo -u postgres createuser --superuser $USER

curl https://mise.run | sh
echo 'eval "$(~/.local/bin/mise activate bash)"' >> ~/.bashrc
source ~/.bashrc
```

**Mac**, after installing [Homebrew](https://brew.sh):

```sh
brew install openssl@3 libyaml libpq vips postgresql@17 mise
brew services start postgresql@17
echo 'export PATH="$(brew --prefix postgresql@17)/bin:$PATH"' >> ~/.zshrc
echo 'eval "$(mise activate zsh)"' >> ~/.zshrc
source ~/.zshrc
```

[mise](https://mise.jdx.dev) installs the Ruby and Node.js versions the project asks for in `.tool-versions`. If you already use asdf, that works too.

#### 3. Get the code

```sh
cd ~
git clone https://github.com/<your GitHub username>/arc_platform.git
cd arc_platform
```

#### 4. Set it up

```sh
mise install          # Ruby and Node.js. Can take 10 minutes or more
npm install -g yarn
bin/setup --skip-server
```

`bin/setup` installs the libraries, builds the styles, creates the database and adds sample data. You can run it again at any time, for example after getting new changes.

#### 5. Start it

```sh
bin/dev
```

Keep this terminal open: it's the running app. Stop it with `Ctrl` + `C`.

### Check that it works

1. Open <http://localhost:3000>. You should see the home page.
2. Sign in as a member: `john.doe@example.com`, password `password-for-dev`.
3. To see the admin side, sign in as `admin@example.com` with the same password. Organization admins must use two-step sign-in, so have an authenticator app ready.

These accounts only exist on your computer.

### Make your first change

1. [Pick an issue](#finding-issues-to-work-on) and leave a comment saying you're working on it.
2. Create a branch: `git switch -c short-name-of-the-change`
3. Make the change. Reload the page to see it.
4. Run the tests and the style check: `bin/rails test` and `bin/rubocop`
5. Commit it, then push it with `git push -u origin HEAD`
6. Open the link that Git prints, and create a pull request to our `main` branch. Someone will review it.

### If something goes wrong

| You see | Do this |
|---|---|
| `connection to server on socket ... failed` | PostgreSQL isn't running: `sudo service postgresql start` (Mac: `brew services start postgresql@17`) |
| `role "..." does not exist` | `sudo -u postgres createuser --superuser $USER` |
| `Your Ruby version is ..., but your Gemfile specified ...` | `mise install`, then close the terminal and open a new one |
| `The asset "tailwind.css" is not present`, or a page without styles | Start the app with `bin/dev`, not `rails server` |
| `Migrations are pending` | `bin/rails db:migrate` |
| `Address already in use` | The app is already running in another terminal. Stop it there, or use another port: `PORT=3001 bin/dev` |

Still stuck? [Open an issue](https://github.com/African-Ruby-Community/arc_platform/issues/new) with the command you ran and the whole error message.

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
