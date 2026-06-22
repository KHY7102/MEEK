# Simulink Blocks Reference — VFD_SinglePhase

This document describes every block used in the programmatically built model `models/VFD_SinglePhase.slx`. The model is created by `scripts/buildVFDModel.m` using **Simscape Electrical** (`fl_lib`, `ee_lib`) and standard **Simulink** blocks.

## Top-Level Overview

```
┌─────────────┐   ┌───────────┐   ┌─────────┐   ┌──────────┐   ┌──────┐
│  AC_Source  │──▶│ Rectifier │──▶│ DC_Link │──▶│ Inverter │──▶│ Load │
└──────┬──────┘   └─────┬─────┘   └────┬────┘   └────┬─────┘   └──────┘
       │                │              │             │
       └────────────────┴──────────────┴─────────────┘
                              │
                    ┌─────────▼─────────┐
                    │   Measurements    │──▶ Scope_Dashboard
                    └───────────────────┘

  SolverCfg ──▶ Gnd (Electrical Reference)
  Rectifier DC− ──▶ Gnd
```

---

## Global Infrastructure

### Solver Configuration
- **Library:** `nesl_utility/Solver Configuration`
- **Purpose:** Configures the Simscape network solver.
- **Setting:** `UseLocalSolver = off` — uses the model-wide implicit solver (`ode23tb`) so 5 kHz IGBT switching is resolved correctly. A local fixed-step solver cannot track the fast gate transitions in this circuit.

### Electrical Reference (Gnd)
- **Library:** `fl_lib/Electrical/Electrical Elements/Electrical Reference`
- **Purpose:** Defines the global electrical ground (0 V reference) for the Simscape network.
- **Connections:** Tied to `Solver Configuration`; rectifier negative DC rail (`Rectifier/DCn`) is also grounded at the top level.

---

## AC_Source Subsystem

Provides the single-phase utility supply.

| Block | Library Path | Parameters | Function |
|-------|-------------|------------|----------|
| **AC Voltage Source** | `fl_lib/.../AC Voltage Source` | `amp = V_rms × √2`, `frequency = f_grid` | Ideal sinusoidal voltage source: \(v(t) = V_{peak}\sin(2\pi f_{grid} t)\) |
| **Electrical Reference** | `fl_lib/.../Electrical Reference` | — | Local ground for the source negative terminal |
| **Connection Port** ×2 | `nesl_utility/Connection Port` | `ACp`, `ACn` (right side) | Simscape boundary ports to the rectifier |

**Signal flow:** `ACSrc` positive → `ACp`; source negative and reference → `ACn`.

---

## Rectifier Subsystem

Full-wave **diode bridge** rectifier converting AC to pulsating DC.

| Block | Library Path | Parameters | Function |
|-------|-------------|------------|----------|
| **Diode** ×4 (`D1`–`D4`) | `fl_lib/.../Diode` | `Vf = 0.6 V`, `Ron = 0.001 Ω` | Ideal diode with forward voltage drop and small on-resistance |
| **Connection Port** ×4 | `nesl_utility/Connection Port` | `ACp`, `ACn`, `DCp`, `DCn` | AC input and DC output boundaries |

### Bridge Topology

```
        ACp ──┬── D1 ──┬── DCp (+)
              │        │
              D4       D2
              │        │
        ACn ──┴── D3 ──┴── DCn (−)
```

**Operation:** During positive AC half-cycle, `D1` and `D2` conduct; during negative half-cycle, `D3` and `D4` conduct. Output is full-wave rectified voltage with ripple at \(2 f_{grid}\).

`Ron` is kept low (1 mΩ) because the default 0.3 Ω would cause excessive losses with the 720 mF capacitor's narrow charge pulses.

---

## DC_Link Subsystem

**LC filter** between rectifier and inverter: series resistor + inductor, shunt capacitor.

| Block | Library Path | Parameters | Function |
|-------|-------------|------------|----------|
| **Resistor** (`Rseries`) | `fl_lib/.../Resistor` | `R = 0.01 Ω` | Limits inrush current and represents wiring resistance |
| **Inductor** (`Ldc`) | `fl_lib/.../Inductor` | `L = 2 mH` | DC choke; widens diode conduction angle, reduces peak charge current |
| **Capacitor** (`Cap`) | `fl_lib/.../Capacitor` | `C = 720 mF`, `vc = V_init` | Energy storage; smooths rectified DC to near-constant bus voltage |
| **Connection Port** ×4 | — | `DCp_in`, `DCn_in`, `DCp`, `DCn` | Input from rectifier, output to inverter |

**Topology (series R–L into shunt C):**

```
DCp_in ── Rseries ── Ldc ──┬── DCp
                            │
                           Cap
                            │
DCn_in ─────────────────────┴── DCn
```

`V_init` is set to approximately \(220\sqrt{2} - 2V_f \approx 310\) V so the capacitor starts near the expected steady-state voltage, reducing startup transients.

---

## Inverter Subsystem

**H-bridge** with four IGBTs and **Sinusoidal PWM (SPWM)** gate control.

### Power Stage

| Block | Library Path | Parameters | Function |
|-------|-------------|------------|----------|
| **IGBT** ×4 (`Q1`–`Q4`) | `ee_lib/.../IGBT (Ideal, Switching)` | No thermal loss data | Ideal switching transistor; conducts when gate voltage exceeds threshold |
| **Diode** ×4 (`DQ1`–`DQ4`) | `fl_lib/.../Diode` | Default | Anti-parallel freewheeling diodes across each IGBT |
| **Connection Port** ×4 | — | `DCp`, `DCn`, `ACp`, `ACn` | DC bus and AC output |

### H-Bridge Layout

```
DCp (+) ── Q1 ──┬── ACp (+)     DCp (+) ── Q3 ──┬── ACn (−)
                │                                │
               Q2                               Q4
                │                                │
DCn (−) ────────┴────────────────────────────────┴── DCn (−)
```

- **Leg 1 (`Q1`, `Q2`):** Connects DC+ to AC output positive when `Q1` is ON; DC− when `Q2` is ON.
- **Leg 2 (`Q3`, `Q4`):** Same for the AC negative terminal.

### Gate Drive Path

Each IGBT gate receives a Simscape physical signal through this chain:

```
SPWM logic (0/1) ──▶ Product ──▶ Simulink-PS Converter ──▶ IGBT gate (LConn1)
                         ▲
                    Constant Vge (15 V)
```

| Block | Library Path | Function |
|-------|-------------|----------|
| **Constant** (`Vge`) | `simulink/Sources/Constant` | Gate ON voltage = 15 V |
| **Product** ×4 (`PgG1`–`PgG4`) | `simulink/Math Operations/Product` | Multiplies 15 V by PWM command (0 or 1) |
| **Simulink-PS Converter** ×4 | `nesl_utility/Simulink-PS Converter` | Converts Simulink signal to Simscape physical signal (V); `InputFilterTimeConstant = 0` for instant switching |

### SPWM Control Logic

| Block | Library Path | Parameters | Function |
|-------|-------------|------------|----------|
| **Sine Wave** (`Vsin`) | `simulink/Sources/Sine Wave` | `Amplitude = m`, `Frequency = 2*pi*f_out` | Modulating reference: \(m\sin(2\pi f_{out} t)\) |
| **Repeating Sequence** (`TriCarrier`) | `simulink/Sources/Repeating Sequence` | Triangle \([1, -1, 1]\) over period \(T_{pwm}\) | PWM carrier waveform |
| **Clock** | `simulink/Sources/Clock` | — | Simulation time for enable logic |
| **Constant** (`EnTime`) | `simulink/Sources/Constant` | `0.2 s` | PWM enable delay (DC bus precharge) |
| **Relational Operator** (`PwmEn`) | `simulink/.../Relational Operator` | `>=` | `Clock >= EnTime` → PWM enabled after 0.2 s |
| **Relational Operator** (`PosHalf`) | `simulink/.../Relational Operator` | `>` | `Vsin > TriCarrier` → positive half-cycle command |
| **Logical Operator** (`NegHalf`) | `simulink/.../Logical Operator` | `NOT` | Inverts `PosHalf` for negative half command |
| **Logical Operator** (`EnPosLogic`, `EnNegLogic`) | `simulink/.../Logical Operator` | `AND` | Gates PWM commands with enable signal |
| **Data Type Conversion** (`DblPos`, `DblNeg`) | `simulink/.../Data Type Conversion` | Output: `double` | Ensures numeric type for Product blocks |

### Gate Assignment (Unipolar SPWM)

| Condition | Gates ON | Leg behavior |
|-----------|----------|--------------|
| Positive half (`Vsin > carrier`) AND enabled | `G1`, `G4` (`Q1`, `Q4`) | ACp → DC+, ACn → DC− |
| Negative half (`Vsin ≤ carrier`) AND enabled | `G2`, `G3` (`Q2`, `Q3`) | ACp → DC−, ACn → DC+ |

Before `t = 0.2` s, all gate commands are zero — IGBTs remain off while the DC link capacitor charges through the rectifier.

---

## Load Subsystem

| Block | Library Path | Parameters | Function |
|-------|-------------|------------|----------|
| **Resistor** (`Rload`) | `fl_lib/.../Resistor` | `R = 50 Ω` | Load resistance |
| **Inductor** (`Lload`) | `fl_lib/.../Inductor` | `L = 20 mH` (if enabled) | Load inductance; optional via `use_inductance` |
| **Connection Port** ×2 | — | `ACp`, `ACn` | From inverter output |

**Topology:** Series RL: `ACp → Rload → Lload → ACn` (or `ACp → Rload → ACn` if inductance disabled).

---

## Measurements Subsystem

Voltage sensing at four circuit nodes, logged to workspace and routed to scope outputs.

| Block | Library Path | Function |
|-------|-------------|----------|
| **Voltage Sensor** ×4 | `fl_lib/.../Voltage Sensor` | Measures differential voltage between two electrical nodes |
| **PS-Simulink Converter** ×4 | `nesl_utility/PS-Simulink Converter` | Converts physical voltage (V) to Simulink signal |
| **To Workspace** ×4 | `simulink/Sinks/To Workspace` | Logs as `Timeseries` with variable names below |
| **Out1** ×4 | `simulink/Sinks/Out1` | Routes signals to `Scope_Dashboard` |

### Measurement Points

| Sensor | Positive node | Negative node | Variable |
|--------|--------------|---------------|----------|
| `Vs1` | AC source + | AC source − | `V_input_AC` |
| `Vs2` | Rectifier DC+ | Rectifier DC− | `V_rectifier` |
| `Vs3` | DC link + | DC link − | `V_dclink` |
| `Vs4` | Inverter AC+ | Inverter AC− | `V_inverter_AC` |

Voltage sensors are **non-invasive** — they do not load the circuit.

---

## Scope_Dashboard Subsystem

| Block | Library Path | Function |
|-------|-------------|----------|
| **In1** ×4 | `simulink/Sources/In1` | Receives the four measurement signals |
| **Scope** (`VFD_AllChannels`) | `simulink/Sinks/Scope` | 4-input scope with labeled channels; `OpenAtSimulationStart = off` |

Layout is configured as a 1×4 display with titles matching signal names. Use this scope during interactive simulation; post-run plotting is handled by `plotVFDResults.m`.

---

## Simscape Connection Conventions

- **Connection Port** blocks define subsystem boundaries for Simscape networks.
- **Left-side ports** connect via `LConn`; **right-side ports** via `RConn` (per `wireTopLevel` comments).
- All electrical elements share the same **conservative** (KCL/KVL) network; Simulink signal blocks (PWM, scope) are isolated via PS/Simulink converters.

---

## Block Libraries Loaded

`buildVFDModel.m` loads these libraries at build time:

| Library | Purpose |
|---------|---------|
| `fl_lib` | Foundation Library electrical elements (R, L, C, diode, sources, sensors) |
| `ee_lib` | Simscape Electrical specialized blocks (IGBT) |
| `nesl_utility` | Solver config, connection ports, unit converters |

---

## Related Scripts

| Script | Interaction with blocks |
|--------|------------------------|
| `initParameters.m` | Sets all block parameter values |
| `buildVFDModel.m` | Creates and wires all blocks |
| `runSimulation.m` | Updates `Inverter/Vsin` frequency and amplitude at runtime |
| `getVFDSignal.m` | Reads `To Workspace` logged data from `simOut` |
