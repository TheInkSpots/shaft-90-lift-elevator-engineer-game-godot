you are game designer Zachtronics; output a detailed game design document; Play on Web; player learn the elevator strategy, scheduling and resource-allocation problem. 

1. different game levels (numbers of elevator, floors, people press button timing... etc...)
2. 2 modes setting in the starting manu; for 1. layman, simple UI button to change the strategy; 2. for engineer, complex configuration, real world, coding.
3. UI style Zachtronics shenzhen io; and clearly show the people are waiting, pressing button, inside the elevator, exit the elevator.

For any game-development task, load the `router` skill first and follow the skill it points to.

# GAME DESIGN DOCUMENT: SHAFT-90

**Working Title:** *SHAFT-90*

**Genre:** Open-Ended Scheduling & Resource-Allocation Puzzle

**Target Platform:** Web (Desktop Browser — zero-install, HTML5 Canvas/WebGL + Web Worker simulation engine)

**Core Fantasy:** You are a 1990s Vertical Transportation Systems Engineer programming the group-dispatch controllers of high-rise buildings, hospitals, and transit hubs inside a browser-based Building Management Terminal.

---

## 1. Design Philosophy: Elevators as Real-World Resource Allocation

An elevator bank is a physical manifestation of classic computer science and operations research problems: **disk scheduling, queueing theory, starvation prevention, and dynamic load balancing**. Every decision creates a measurable tradeoff—minimizing average wait time often causes **starvation** for a single passenger on a quiet floor; chasing every call immediately causes **elevator bunching** and wasted motor energy.

*SHAFT-90* follows core Zachtronics principles adapted for the browser:

1. **Playable in 10 seconds, deep for 100 hours.** Because it runs natively on the web, players jump straight into a live building simulation with zero setup.
2. **Dual-entry design.** Non-programmers learn scheduling intuition through tactile dispatch switches; engineers dive straight into real-world physics and event-driven code.
3. **No single "correct" algorithm.** Any strategy that meets the building's Service Level Agreement (SLA) passes. Post-level **Pareto histograms** compare your solution against global players across conflicting metrics.
4. **Deterministic verification.** Every simulation runs on a fixed-timestep, seeded PRNG inside a Web Worker. Identical inputs always produce identical passenger arrivals, making debugging exact and solutions shareable via URL.

### Pedagogical Mapping

| Real-World Concept | In-Game Manifestation |
| --- | --- |
| **Scheduling Algorithms** | Comparing FCFS, Nearest-Car, SCAN (Elevator Algorithm), LOOK, and C-SCAN under live traffic. |
| **Tail Latency vs. Throughput** | Balancing **Average Wait Time** against **Max Wait Time (Starvation)** so edge floors aren't ignored. |
| **Queueing Theory & Little's Law** | Managing lobby queue buildup during 08:55 AM arrival bursts before passengers abandon the queue. |
| **Spatial Partitioning (Zoning)** | Assigning cars to Low-Rise / High-Rise zones, Express shafts, or Odd/Even floors to eliminate bunching. |
| **Predictive Pre-Positioning** | Parking idle cars at high-probability floors (e.g., Ground Lobby before morning rush, top floors before 17:00). |

---

## 2. Two Play Modes: Layman vs. Engineer

Every level in *SHAFT-90* is playable in both modes, with separate global histograms so players compete fairly within their tier.

### Mode 1: Dispatch Console (Layman / Policy Mode)

Designed for players who want to master scheduling strategy without writing code. The interface resembles a physical 1990s electromechanical control panel with switches, dials, and rule cards.

* **Core Strategy Selector (One-Click Toggles):**
* `FCFS` (First-Come, First-Served)
* `NEAREST` (Dispatch closest idle car)
* `SCAN` (Sweep full shaft up and down)
* `LOOK` (Reverse direction once no further calls exist ahead)


* **Behavioral Modifiers (Toggle Switches):**
* **Idle Parking:** `[Stay Put]` / `[Return to Lobby]` / `[Spread Evenly]`
* **Zone Split:** Drag visual floor brackets on the shaft diagram to restrict specific cars to specific floor ranges (e.g., Car A: Floors 1–8, Car B: Floors 1, 9–16).
* **Full-Car Bypass:** `[ON/OFF]` — Skip hall calls when at 100% weight capacity.
* **Anti-Starvation Override:** Slider from `30s` to `180s` — Forces the nearest car to break its current rule if any passenger waits longer than the threshold.


* **Time-of-Day Scheduler:** A simple 3-block timeline (`Morning`, `Midday`, `Evening`) letting players swap policies automatically as traffic shifts.

### Mode 2: Controller IDE (Engineer / Real-World Code Mode)

Designed for software engineers, CS students, and optimization addicts. Unlocks real-world physical constraints, raw sensor telemetry, and an embedded code editor running deterministic JavaScript/TypeScript inside a sandboxed Web Worker.

* **Real-World Constraints Unlocked:**
* **Kinematics:** Acceleration ($1.2\text{ m/s}^2$), max speed, and jerk limits—short 1-floor hops are disproportionately expensive in time and energy.
* **Door Mechanics:** Open/close duration, passenger boarding rate, and infrared door-sensor re-triggers when latecomers rush in.
* **Load & Power:** Exact passenger weight (kg), motor peak current limits, and counterweight energy modeling (moving a half-full car uses less kWh than moving an empty or overloaded car).
* **Hall-Call vs. Destination Dispatch:** Early levels only expose UP/DOWN buttons; later levels unlock keypad **Destination Control Systems (DCS)** where you know every waiting passenger's exact target floor *before* assigning a car.


* **The Event-Driven Controller API:** Players implement clean hooks with a strict per-tick CPU instruction budget.

```javascript
// Example Mode 2 Controller Skeleton
export function onHallCall(call, building) {
  // call: { floor, direction, timestamp, targetFloor? }
  // Assigns a car or pushes to a custom priority queue
  const bestCar = building.cars
    .filter(c => c.loadKg < c.maxLoadKg - 80)
    .sort((a, b) => scoreCar(a, call) - scoreCar(b, call))[0];

  if (bestCar) bestCar.queueStop(call.floor);
}

export function onCarIdle(car, building) {
  // Pre-position idle cars based on current building clock
  if (building.clockSec < 3600) car.moveTo(1);
}

```

### The Bridge: "Inspect Underlying Logic"

At any time in Mode 1, players can click **Inspect Logic** to view the exact Mode 2 code generated by their switchboard settings—and optionally fork it into Mode 2 to hand-tune edge cases.

---

## 3. Campaign & Level Progression

The campaign spans **16 mandatory contracts** across 4 Acts, systematically varying **elevator count**, **floor count**, **shaft topology**, and **passenger button-press timing distributions**.

| Act & Level | Building Type | Floors | Cars | Passenger Timing & Traffic Profile | Core Problem Taught |
| --- | --- | --- | --- | --- | --- |
| **1-1: Walk-Up Retrofit** | Small Clinic | 6 | 1 | Steady random Poisson arrivals (1–2 pax/min) | FCFS vs. SCAN/LOOK basics |
| **1-2: Twin Shafts** | Boutique Hotel | 10 | 2 | Inter-floor random calls + checkout waves | Preventing two cars from answering the same call |
| **1-3: The Morning Rush** | Regional Office | 14 | 3 | **Up-Peak Burst:** 85% arrive at Floor 1 between 08:45–09:15 | Lobby starvation & idle return-to-lobby |
| **1-4: Lunch Crunch** | Tech Hub | 16 | 3 | **Two-Way Peak:** Simultaneous down-calls to cafeteria (F2) and up-calls back | Severe car bunching & directional thrashing |
| **2-1: Dead Zones** | Mixed-Use Tower | 20 | 4 | Heavy traffic on F1–F5 and F16–F20; sparse middle floors | Static zoning vs. dynamic demand |
| **2-2: The Penthouse** | Luxury Condo | 24 | 3 | Low volume, but F24 VIP button demands under 25s wait | Priority queues without starving lower floors |
| **2-3: Freight & Fragile** | Logistics Center | 12 | 3 | Heavy cargo loads (max weight hit at 2 pax) + slow door dwell | Capacity-aware dispatch & full-car bypass |
| **2-4: Shift Change** | Factory Annex | 18 | 4 | **Periodic Step-Waves:** 60 passengers hit buttons within 10 seconds every hour | Batching, pre-staging, and queue smoothing |
| **3-1: St. Jude General** | Hospital | 15 | 4 | Normal visitors + unpredictable **Code Blue** lockouts reserving 1 car immediately | Dynamic reallocation under sudden capacity loss |
| **3-2: Sky Lobby** | Supertall Tower | 40 | 6 | 2 Express Shuttles (F1 to F20) + 4 Local Cars; high transfer volume | Multi-stage hub-and-spoke synchronization |
| **3-3: Destination Keypads** | Financial HQ | 32 | 6 | **DCS Enabled:** Exact destinations known at lobby; extreme 08:59 burst | Grouping passengers by destination to cut stops |
| **3-4: Brownout Protocol** | Old High-Rise | 22 | 4 | Building power cap: max 2 cars may accelerate simultaneously | Power scheduling & staggered departures |
| **4-1: Maintenance Window** | Metro Plaza | 28 | 5 | Car #3 goes offline mid-day for 20 minutes; traffic spikes simultaneously | Graceful degradation & fault tolerance |
| **4-2: Adversarial Crowd** | Convention Hall | 16 | 4 | Impatient guests press **both UP and DOWN** buttons, then abandon after 45s | Ghost-call mitigation & abandonment modeling |
| **4-3: 24-Hour Stress** | Airport Hotel | 30 | 6 | Full diurnal cycle: 05:00 checkout, 12:00 cleaning, 18:00 check-in, 02:00 idle | Adaptive state machines & regime detection |
| **4-4: The Spire** | Megatall Benchmark | 60 | 10 | Asymmetric shafts, express/local splits, VIP overrides, and surge storms | Capstone synthesis of all scheduling concepts |

---

## 4. Web-Native UI & Debugging Suite

Designed for a **16:9 desktop browser viewport** with zero wasted chrome, styled after a crisp 1990s phosphor-amber and industrial-slate CAD workstation.

### Viewport Layout

* **Left Panel (40% width) — Live Shaft Cross-Section:** Real-time animated cutaway of all shafts, floors, waiting passenger queues (color-coded by patience: green, amber, flashing red), car weight bars, and directional arrows.
* **Right Panel (60% width) — Control & Analysis Workspace (Tabbed):**
* **Tab 1: Controller** (Displays either the **Mode 1 Switchboard** or the **Mode 2 Code Editor** with syntax highlighting and inline error markers).
* **Tab 2: Space-Time Diagram** (The authentic vertical-transportation engineering chart plotting Floor on the Y-axis and Time on the X-axis, drawing each car's trajectory as a colored line—instantly revealing bunching and deadhead empty trips).
* **Tab 3: Wait-Time Heatmap** (Floor-by-floor bar graph exposing which specific floors are being starved).
* **Tab 4: Technical Manual** (Built-in searchable specification detailing exact motor power formulas, door timings, and API docs).


* **Top Bar — Deterministic Transport Controls:**
* `RESET` | `STEP (+1s)` | `PLAY (1×)` | `FAST (10×)` | `WARP (100×)` | `SKIP TO SLA VIOLATION`
* Live KPI Strip: **Clock**, **Delivered Pax**, **Avg Wait**, **Max Wait**, **Energy (kWh)**.



### Web-Specific Features

* **Web Worker Sandbox:** User code in Mode 2 executes in an isolated Worker with a watchdog timeout, so an infinite `while(true)` loop cleanly halts the simulation with a *"Controller Watchdog Fault"* instead of freezing the browser tab.
* **One-Click Share Links:** Both Mode 1 switchboard presets and Mode 2 scripts serialize into compressed Base64 URL hashes, letting players share solutions in chat or classrooms with zero backend accounts required.
* **Custom Level Builder:** Players can define floor counts, elevator counts, and draw custom passenger arrival curves on a timeline, then export a playable challenge URL.

---

## 5. Verification, Metrics & Histograms

To prevent players from hardcoding arrival timestamps, every contract runs **4 Verification Passes**:

1. **Nominal Schedule:** Visible, deterministic traffic profile used during development and debugging.
2. **3 Hidden Stress Seeds:** Perturbed arrival timings, slight burst shifts, and varied destination mixes.

### Global Pareto Histograms

Upon clearing all 4 passes within the contract's SLA (e.g., *0 abandoned passengers, Max Wait under 90s*), the terminal renders three global distribution histograms:

1. **Average Wait Time (seconds):** Measures overall passenger throughput.
2. **Peak / Max Wait Time (seconds):** Measures fairness and starvation resistance.
3. **Total Energy Consumed (kWh):** Measures mechanical efficiency and elimination of unnecessary empty-car movement.

Optimizing for **Energy** naturally degrades **Wait Time**; optimizing for **Average Wait Time** often spikes **Max Wait Time**. Players can save up to **4 Solution Slots** per level to chase different corners of the Pareto frontier.


//

Zachtronics UIs are built around **diegetic engineering workspaces**—instead of hiding complexity behind glossy game menus, they expose raw state, timing, and constraints directly on screen like real CAD tools, IDEs, and test benches.

---

### 1. The Diegetic Shell & Meta-Navigation

* **Simulated OS / Terminal Desktop:** Games like *SHENZHEN I/O*, *EXAPUNKS*, and *Last Call BBS* frame the entire experience inside a retro operating system or workstation with window chrome, taskbars, and file browsers.
* **Inbox / Spec Viewer:** Missions arrive as diegetic emails (*SHENZHEN I/O*), zine articles (*EXAPUNKS*), or BBS posts (*Last Call BBS*) containing narrative flavor alongside exact input/output requirements.
* **Solution Slot Tabs:** A compact tab bar (usually 3–4 slots per puzzle) letting players maintain separate builds for different optimization goals (e.g., one for lowest cost, one for fastest cycles) without overwriting working solutions.
* **Built-In Solitaire Button:** A persistent desktop icon or menu item launching the game's custom solitaire variant (*Solitaire*, *Sigmar's Garden*, *Hack*Match*) as a low-friction mental reset.

### 2. The Workspace & Authoring Canvas

* **Constrained Spatial Grid:** A fixed rectangular PCB (*SHENZHEN I/O*), hex board (*Opus Magnum*, *MOLEK-SYNTEZ*), or node network (*TIS-100*, *EXAPUNKS*) where physical layout is part of the puzzle.
* **Component / Part Palette:** A docked tray displaying available parts, instructions, or glyphs—always paired with their **cost** (yuan, gold, or power) right on the icon.
* **Inline Code Editors:** Micro-IDE windows embedded directly inside components or nodes, featuring strict line/character limits, syntax highlighting, and an active **program counter highlight** that tracks the currently executing line.
* **Design Annotations:** Optional sticky notes or text labels (*SHENZHEN I/O*) so players can document their own circuits and signal buses.

### 3. Simulation & Debugging Controls

* **Transport Bar:** Standardized VCR-style controls—**Stop/Reset**, **Step Forward (1 cycle)**, **Play (1×)**, and **Fast-Forward / Advance to Failure**—allowing deterministic inspection of every tick.
* **Verification Table / Oscilloscope:** A live expected-vs-actual readout. In *SHENZHEN I/O*, this is a multi-channel waveform graph showing voltage over time; in *TIS-100* and *EXAPUNKS*, it is a tabular I/O diff view that immediately flags the exact cycle a mismatch occurs.
* **Live State Inspectors:** Real-time numerical readouts on registers (`ACC`, `DAT`, `X`), wire pins, or molecule bonds that update on every clock tick so players never have to guess internal state.
* **Inline Error Callouts:** Hard-stop overlays pointing directly to the offending tile, collision, or instruction (e.g., *"Collision detected"*, *"Pin contention"*, *"Out of bounds"*).

### 4. Evaluation & Sharing

* **Multi-Metric Histograms:** Rather than traditional ranked leaderboards, Zachtronics uses 3-axis distribution histograms (e.g., **Cost**, **Cycles**, **Area/Lines/Power**) that plot the player's score against the global aggregate. This visually communicates Pareto tradeoffs without shaming suboptimal solutions.
* **Automated GIF Recorder:** A one-click export button on the victory screen (*Opus Magnum*, *Infinifactory*, *MOLEK-SYNTEZ*) that captures a clean, looping animation of the working machine.

### 5. Externalized UI (Out-of-Game)

* **Printable PDF Manuals & Zines:** Reference tables, instruction sets, and datasheets are deliberately moved *outside* the game UI into formatted PDFs designed to be opened on a second monitor or printed into a binder.

---

### Summary: UI Element to Player Behavior

| UI Element | Primary UX / Engineering Purpose |
| --- | --- |
| **Transport Bar (Step / Fast-Forward)** | Turns debugging into deterministic root-cause analysis. |
| **Oscilloscope / I/O Diff Table** | Exposes exact timing mismatches and edge-case failures. |
| **Inline Code + Program Counter** | Ties abstract logic directly to physical spatial location. |
| **3-Axis Histograms** | Encourages iterative optimization and tradeoff awareness. |
| **External PDF Manual** | Trains players to read technical documentation instead of relying on tooltips. |
