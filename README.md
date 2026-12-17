# NOS3 + SpaceCOP Lab

[![NOS3 and SpaceCOP demo](https://img.youtube.com/vi/U1ZdWGMI7rw/maxresdefault.jpg)](https://www.youtube.com/watch?v=U1ZdWGMI7rw)

A short walkthrough of the finished lab: the simulated spacecraft running, a command
sent from COSMOS, and SpaceCOP reacting to it.

This repo is my build notes for getting NASA's NOS3 spacecraft simulator running in a
VMware VM with SpaceCOP, the intrusion detection system that ships with it, switched on.
It is for anyone who wants a spacecraft to practise against — security people with no
space background, space people with no security background, or anyone curious about what
an attack on a satellite actually looks like. The scripts in `scripts/` are the steps I
ended up with after doing it by hand first, so you can either read the walkthrough or
just run `./setup.sh`.

## Overview

NOS3 (NASA Operational Simulator for Small Satellites) is a complete spacecraft on your
laptop. It runs real flight software — NASA's core Flight System, cFS — against simulated
hardware: reaction wheels, sun sensors, a GPS receiver, a radio. The 42 simulator handles
orbital dynamics and attitude, so the spacecraft really does fly around a model of Earth.
COSMOS is the ground station you command it from. All of it runs in Docker containers.

SpaceCOP is the part I care about here. It ships as a submodule of NOS3 and runs as a cFS
application aboard the simulated spacecraft, watching telemetry and commands for things
that look wrong. When it sees one, it maps the behaviour to
[SPARTA](https://sparta.aerospace.org/), The Aerospace Corporation's framework of space
system attack techniques, and reports it. It is not enabled by default — you have to
point the mission config at the research spacecraft, which is what step 5 does.

What you end up with is a spacecraft you can fly, command, and misbehave against, with a
detection system aboard that tells you which known technique your misbehaviour matches.

```
your machine
  └── VMware Workstation
        └── Ubuntu 22.04 VM
              └── Docker
                    ├── cFS flight software  ── SpaceCOP app
                    ├── 42 dynamics simulator
                    ├── simulated hardware (radio, GPS, sensors, wheels)
                    └── COSMOS ground station
```

## What you get

![The NOS3 lab running: the launcher, 42's spacecraft and ground track views, the COSMOS Command and Telemetry Server, and the NOS Engine terminal](docs/img/hero.png)

Clockwise from the left: the **NOS3 Launcher**, which is where every other window is
started from; **42**'s unit sphere and spacecraft views, showing attitude and the vectors
the sensors are tracking; the **COSMOS Command and Telemetry Server**, with its interfaces
connected and byte counters climbing, and the log line from the `CFE_TIME_SET_TIME`
command sent in [step 6](#6-first-test); **42 Map**, with the ground track; and the
**NOS Engine Server** terminal underneath, which is the bus all the simulated hardware
talks over.

## Prerequisites and versions

These are the versions I used. Other combinations very likely work — this is just the one
I can vouch for.

| Component | Version tested | Notes |
|---|---|---|
| Guest OS | Ubuntu 22.04.5 LTS (64-bit) | Desktop, not Server — COSMOS and 42 need a desktop |
| VMware | Workstation 17.5 or later | The VM hardware compatibility the wizard offered |
| VM sizing | 8 GB RAM / 4 CPU cores / 64 GB disk | NAT networking |
| Docker Engine | 29.10.2 | From Docker's own apt repository, not Ubuntu's |
| NOS3 commit | `1dadc685` | Pinned in `scripts/02-get-nos3.sh` |

The host just needs to run VMware Workstation and have the RAM and disk to spare for the
VM. Git and Python come from the Ubuntu archive; `scripts/01-install-deps.sh` installs
whatever versions 22.04 ships.

## Quick start

Create the Ubuntu VM first (see [Setup step 1](#1-create-the-vm)), then inside the VM:

```bash
git clone https://github.com/intspired/nos3-spacecop-lab.git && cd nos3-spacecop-lab && ./setup.sh
```

`setup.sh` runs the five steps in `scripts/` in order, stops at the first one that
fails and tells you which it was. No logout is needed partway through: once
`01-install-deps.sh` has added you to the `docker` group, `setup.sh` runs the
remaining steps under `sg docker` so they pick the new group up straight away,
falling back to calling Docker through `sudo` if `sg` is unavailable.

The first build pulls Docker images and takes a long time; leave it running.

To run the steps yourself instead, or to re-run just one of them:

```bash
./scripts/00-check-host.sh       # checks Ubuntu version, RAM, disk and connectivity
./scripts/01-install-deps.sh     # installs Docker, Git and Python tooling
#    --> log out and back in here, or let setup.sh handle the docker group for you
./scripts/02-get-nos3.sh         # clones NOS3 and its submodules, including SpaceCOP
./scripts/03-build-launch.sh     # creates the venv, runs make prep / make / make launch
./scripts/04-enable-spacecop.sh  # switches to the SpaceCOP config and rebuilds
```

To shut the simulator down: `./scripts/stop.sh`

The two scripts that launch NOS3 share `scripts/lib-launch.sh`, which grants the
containers access to the X server and then checks that the launch actually produced
running containers.

Everything here is re-runnable. `setup.sh` and every script under `scripts/` can be run
again after a failure: installed packages, an existing clone and an already-applied
config edit are all left alone. Re-running `setup.sh` after a complete run does rebuild
NOS3 from clean, which is slow — to just bring the simulator back up, use
`./scripts/03-build-launch.sh`.

Defaults can be overridden with environment variables, for example
`NOS3_DIR=/opt/nos3 ./setup.sh`.

## Setup

The steps below are the manual walkthrough. Each one names the script that automates it.

### 1. Create the VM

Install VMware Workstation on the host, download the Ubuntu 22.04 **Desktop** ISO, and
walk through **File > New Virtual Machine**. The defaults are mostly fine; the three
things worth changing are the disk, the memory and the processor count.

Give the disk 64 GB. The wizard recommends 20 GB, which is not enough — the Docker
images, the cFS build and the 42 simulator together will fill it. Storing the disk as a
single file is slightly faster if the host filesystem can take a file that size.

![VMware's Specify Disk Capacity step, set to 64 GB and stored as a single file](docs/img/01-vm-disk.png)

Then open **Customize Hardware** and set memory to 8192 MB and processors to 4 cores.
The summary page should look like this before you click Finish:

![The VMware wizard summary: 64 GB disk, 8192 MB memory, 4 CPU cores, NAT networking](docs/img/01-vm-summary.png)

Let Ubuntu install, then install VMware Tools (or `open-vm-tools-desktop`) so the display
resizes with the window — NOS3 opens a lot of windows at once and a small screen is
painful.

**Checkpoint:** Ubuntu boots to the desktop, the window resizes with VMware, and
`free -g` and `df -h ~` show roughly 8 GB of RAM and 50+ GB free.

### 2. Install dependencies in the VM

Automated by **`scripts/01-install-deps.sh`**. Run **`scripts/00-check-host.sh`** first to confirm
the VM meets the requirements.

NOS3 prerequisites:

```bash
sudo apt-get update
sudo apt-get install -y git python3-pip python3-venv python3-dev
```

Then Docker Engine, following Docker's official Ubuntu instructions:

```bash
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

Finally, run Docker without `sudo`:

```bash
sudo groupadd -f docker
sudo usermod -aG docker "$(id -un)"
```

Log out and back in (or reboot) so the group membership takes effect.

> The NOS3 installation page lists the Docker commands without the `sources.list.d/docker.list`
> line. It is needed: `docker-ce` is not in the Ubuntu archive, so `apt` cannot find the package
> until Docker's repository is added.

**Checkpoint:** `docker run hello-world` works without `sudo`.

### 3. Get NOS3 and SpaceCOP

Automated by **`scripts/02-get-nos3.sh`**.

```bash
git clone https://github.com/nasa/nos3.git ~/nos3
cd ~/nos3
git checkout 1dadc685
git submodule update --init --recursive
```

The checkout pins NOS3 to the commit in the versions table. `main` moves, and a later
commit may not behave the way these notes describe; drop the `git checkout` (or set
`NOS3_REF=main`) if you would rather track upstream.

SpaceCOP ships as the `components/spacecop` submodule, so the recursive submodule
update is what pulls it in. Expect this to take a while.

**Checkpoint:** SpaceCOP appears in the submodule list, with a commit SHA and no leading `-`:

```bash
git -C ~/nos3 submodule status --recursive | grep -i spacecop
```

A leading `-` means the submodule is registered but not initialised — re-run the
`git submodule update --init --recursive` above.

### 4. Build and launch NOS3

Automated by **`scripts/03-build-launch.sh`**.

```bash
cd ~/nos3
make prep
python3 -m venv .venv
source .venv/bin/activate
make
xhost +local:docker
make launch
```

`make prep` only needs to run on the first build. The script tracks this and skips it
afterwards; force it again with `./scripts/03-build-launch.sh --prep`.

`xhost +local:docker` is what lets the containers draw on the VM's desktop. Without it
the launch looks like it worked and no windows ever appear.

`make launch` returns success even when the containers fall over on startup, so the
script checks `docker ps` afterwards and fails loudly if nothing is running. The first
build is the slow one — nearly all of it is pulling and building images — and later
launches take a fraction of that.

**Checkpoint:** `docker ps` lists running containers, and the NOS3 Launcher, 42 and the
COSMOS windows open on the desktop.

### 5. Enable SpaceCOP

Automated by **`scripts/04-enable-spacecop.sh`**.

Point the mission config at the research spacecraft config, which is the one with
SpaceCOP enabled. In `~/nos3/cfg/nos3-mission.xml`:

```xml
<sc-1-cfg>spacecraft/sc-research-config.xml</sc-1-cfg>
```

Then rebuild and relaunch:

```bash
cd ~/nos3
make stop
make clean
make
xhost +local:docker
make launch
```

The script backs the original config up to `cfg/nos3-mission.xml.orig` before editing,
and `./scripts/04-enable-spacecop.sh --revert` restores it and rebuilds.

**Checkpoint:** the flight software (cFS) terminal shows the SpaceCOP app initialising
during startup.

### 6. First test

A harmless way to make SpaceCOP report something is to step the spacecraft clock.

1. In the **NOS3 Launcher**, start the **Command and Telemetry Server** and wait for its
   interfaces to show as connected. Nothing else in COSMOS can send or receive until this
   is running.
2. Back in the Launcher, open **Command Sender**.
3. Choose target **CFS** and command **CFE_TIME_SET_TIME**.
4. Set **SECONDS** to `1750000000`, leave **MICROSECONDS** at `0`, and send it.
5. Switch to the **flight software terminal tab** and watch the output.

That seconds value is a Unix timestamp in mid-2025, far from where the simulated clock
currently is, so the command lands as a large unexplained jump in spacecraft time.
SpaceCOP picks it up and raises an event naming **GNTM-6**, the SPARTA Indicator of
Behavior for time desynchronisation. The related technique is
[EX-0012.12 System Clock](https://sparta.aerospace.org/technique/EX-0012/12/) — an
attacker shifting a spacecraft's clock to break key validity windows, stored command
timing, or the correlation of telemetry with ground observations.

That is the whole loop: a legitimate-looking command, a behaviour that does not fit, and
a detection mapped to a known technique. Worth reading alongside it is
[NOS3 SpaceCOP Limitations](https://nos3.readthedocs.io/en/latest/NOS3_SpaceCOP_Limitations.html),
which lists the detections that are degraded or disabled because the flight software is
running in a container rather than on real hardware.

### 7. Stop and clean up

Automated by **`scripts/stop.sh`**.

```bash
cd ~/nos3
make stop
docker ps          # confirm no NOS3 containers are left
```

`make clean` additionally removes the build output, and `make uninstall` removes the
Docker images NOS3 installed.

Once the simulator has stopped, shut the guest down from inside Ubuntu
(`sudo shutdown -h now`, or the desktop power menu) rather than suspending or powering
off the VM from VMware, so the containers and filesystem close cleanly.

## Troubleshooting

These are the things that actually cost me time.

**The host check warns about RAM on a VM I had given 8 GB**

- *Symptom:* `00-check-host.sh` reports the VM is below the memory minimum even though
  VMware is set to 8192 MB.
- *Cause:* the guest never sees the full 8 GB. Firmware and the kernel take their cut, so
  `/proc/meminfo` reports around 7.7 GB and a naive `>= 8` test fails on a correctly sized VM.
- *Fix:* the check now warns below 7 GB, so a real 8 GB VM passes. If you still see the
  warning you genuinely have less than 7 GB — raise the VM's memory. To override it anyway:
  `MIN_RAM_GB=4 ./scripts/00-check-host.sh`.

**`git clone` or `git push` rejects my GitHub password**

- *Symptom:* `remote: Support for password authentication was removed`, and the clone or
  push fails even though the password is correct.
- *Cause:* GitHub stopped accepting account passwords over HTTPS in 2021. The prompt still
  says "Password", which is misleading — it wants a token.
- *Fix:* create a personal access token (Settings > Developer settings > Personal access
  tokens) and paste that at the password prompt, or switch the remote to SSH. Cloning NOS3
  itself is public and needs neither.

**`docker` says permission denied right after installing it**

- *Symptom:* `permission denied while trying to connect to the Docker daemon socket`,
  and everything works again as soon as you put `sudo` in front.
- *Cause:* `usermod -aG docker` only affects new login sessions. The shell you ran it from
  still has the old group list, so the socket is off limits.
- *Fix:* **log out and back in, or reboot** — that is the real fix, and worth doing before
  the long build. `newgrp docker` patches the current shell if you do not want to.
  `setup.sh` sidesteps it by running the later steps under `sg docker`.

**Command Sender has no targets, or sending does nothing**

- *Symptom:* Command Sender opens but the target list is empty, or a command is accepted
  and the spacecraft never responds.
- *Cause:* the COSMOS tools do not talk to the spacecraft directly. Everything routes
  through the Command and Telemetry Server, and until that is up there is nothing to route
  through.
- *Fix:* start **Command and Telemetry Server** from the NOS3 Launcher first and wait for
  its interfaces to show connected, then open Command Sender.

**COSMOS is not at any URL I try in the browser**

- *Symptom:* `localhost:2900` and friends return nothing, and there is no web UI anywhere.
- *Cause:* NOS3 uses COSMOS 4.5, which is a Qt desktop application. The browser-based
  interface arrived in COSMOS 5 / OpenC3, which is a different product.
- *Fix:* use the windows on the VM desktop. Everything is launched from the NOS3 Launcher;
  there is no page to browse to.

**The launch succeeds but no windows open**

- *Symptom:* `make launch` finishes without errors, `docker ps` shows containers, and the
  desktop stays empty.
- *Cause:* the containers draw on the VM's X server and are not allowed to connect to it.
- *Fix:* `xhost +local:docker` before `make launch` — both launch scripts do this. Over
  plain SSH with no desktop session there is no X server to grant access to, so run this
  from the VM's own desktop.

## References

**NOS3**

- [nasa/nos3](https://github.com/nasa/nos3) — the official NASA repository
- [NOS3 documentation](https://nos3.readthedocs.io/en/latest/) — ReadTheDocs
- [Scenario — Installation](https://nos3.readthedocs.io/en/latest/Scenario_Install.html) — prerequisites, Docker setup and VM sizing
- [Architecture](https://nos3.readthedocs.io/en/latest/Architecture.html) — how the containers fit together
- [Scenario — COSMOS](https://nos3.readthedocs.io/en/latest/Scenario_COSMOS.html) — the ground station
- [Scenario — Nominal Operations](https://nos3.readthedocs.io/en/latest/Scenario_Nominal_Ops.html)

**SpaceCOP**

- [Scenario — SpaceCOP](https://nos3.readthedocs.io/en/latest/Scenario_SpaceCOP.html) — the config change and the GNTM-6 walkthrough
- [NOS3 SpaceCOP Limitations](https://nos3.readthedocs.io/en/latest/NOS3_SpaceCOP_Limitations.html) — detections that are degraded because cFS runs in Docker
- [the-aerospace-corporation/spacecop-ce](https://github.com/the-aerospace-corporation/spacecop-ce) — SpaceCOP upstream

**SPARTA**

- [SPARTA](https://sparta.aerospace.org/) — The Aerospace Corporation's space system attack framework
- [Indicators of Behavior](https://sparta.aerospace.org/related-work/iob) — the full IOB list
- [GNTM-6](https://sparta.aerospace.org/related-work/iob/GNTM-6) — the IOB raised by the step 6 test
- [EX-0012.12 System Clock](https://sparta.aerospace.org/technique/EX-0012/12/) — the related technique

## Disclaimer

I am not affiliated with NASA, The Aerospace Corporation, or anyone else involved in
building NOS3, SpaceCOP or SPARTA, and nothing here is endorsed by them. These are my own
notes from getting the lab working, and I have no doubt some of it could be done better.

This is for learning and lab use, on a simulator running on hardware you own. Everything
described here happens inside a VM on your own machine.

NOS3, SpaceCOP, cFS, COSMOS and 42 are all covered by their own licences, which is worth
reading if you plan to do anything beyond running them locally. This repo only documents
how to set them up — it does not include or redistribute any of their code.
