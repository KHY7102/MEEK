# Single-Phase VFD Simulation

A MATLAB/Simulink project that models a **single-phase Variable Frequency Drive (VFD)** using **Simscape Electrical**. The model is built programmatically from scripts, simulated at adjustable output frequencies, and post-processed with voltage plots and command-window logging.

## What This Project Does

The simulation follows the power path of a typical single-phase VFD:

```
AC Grid → Rectifier → DC Link → H-Bridge Inverter (SPWM) → RL Load
```

Four voltages are measured and logged along the path:

| Signal | Location |
|--------|----------|
| `V_input_AC` | Grid / AC source terminals |
| `V_rectifier` | Rectifier DC output (before DC choke) |
| `V_dclink` | DC link capacitor terminals |
| `V_inverter_AC` | Inverter AC output (load terminals) |

## Requirements

- MATLAB R2020b or newer (Simscape Electrical recommended)
- Simulink
- Simscape
- Simscape Electrical (`ee_lib`, `fl_lib`, `nesl_utility`)

## Quick Start

From the project root in MATLAB:

```matlab
runVFD          % build model (if needed), simulate at 50 Hz
runVFD(25)      % simulate at 25 Hz output
runVFD(60)      % simulate at 60 Hz output
```

Or step by step:

```matlab
setupProject(true)   % add paths, load parameters, rebuild model
runSimulation(50)    % run simulation and plot results
```

## Project Structure

```
inverter/
├── runVFD.m                 % One-click entry point
├── setupProject.m           % Path setup, parameter load, model build
├── models/
│   └── VFD_SinglePhase.slx  % Generated Simulink model (not in repo until built)
├── scripts/
│   ├── initParameters.m     % All simulation parameters
│   ├── buildVFDModel.m      % Programmatic model builder
│   ├── runSimulation.m      % Run sim, log, and plot
│   ├── plotVFDResults.m     % Voltage dashboard + PWM zoom figure
│   ├── logVFDResults.m      % Command-window summary
│   ├── getVFDSignal.m       % Extract logged signals from simOut
│   └── filterFundamental.m  % Low-pass fundamental extraction (utility)
├── README.md
├── simulink_blocks.md       % Block-by-block model reference
└── theory.md                % Equations and control theory
```

## Default Parameters

Key values are defined in `scripts/initParameters.m`:

| Parameter | Default | Description |
|-----------|---------|-------------|
| `V_ac_rms` | 220 V | Single-phase grid RMS voltage |
| `f_grid` | 50 Hz | Grid frequency |
| `C_dc` | 720 mF | DC link capacitor |
| `L_dc` | 2 mH | DC choke |
| `f_pwm` | 5 kHz | SPWM carrier frequency |
| `f_out` | 50 Hz | Inverter output frequency |
| `mod_idx` | 0.9 | SPWM modulation index |
| `R_load` | 50 Ω | Load resistance |
| `L_load` | 20 mH | Load inductance |
| `StopTime` | 1.0 s | Simulation duration |
| `Solver` | `ode23tb` | Stiff solver for switching |

Change parameters in `initParameters.m`, then run `setupProject(true)` to rebuild the model, or `runSimulation()` for runtime-only changes to `f_out` and sine-wave amplitude.

## Simulation Output

After `runSimulation()` or `runVFD()`:

1. **Command window** — settings summary, per-signal statistics, and sampled time series (`logVFDResults.m`).
2. **Figure: VFD Voltage Dashboard** — four subplots showing the last ~80 ms of steady-state waveforms.
3. **Figure: Inverter PWM Detail** — zoomed view of the last 2 ms of inverter output with fundamental overlay.

Logged signals are available in `simOut`:

```matlab
[t, v] = getVFDSignal(simOut, 'V_dclink');
```

## Model Architecture

The Simulink model `VFD_SinglePhase` contains these subsystems (built by `buildVFDModel.m`):

| Subsystem | Role |
|-----------|------|
| `AC_Source` | 220 V / 50 Hz sinusoidal supply |
| `Rectifier` | Full-wave diode bridge |
| `DC_Link` | Series R–L choke + shunt capacitor |
| `Inverter` | H-bridge IGBTs with SPWM gate drive |
| `Load` | Series RL load |
| `Measurements` | Voltage sensors at four nodes |
| `Scope_Dashboard` | Four-channel scope for live viewing |

Top-level wiring connects the power stages in series and taps measurement points in parallel. The rectifier negative rail is tied to the global `Electrical Reference` (ground).

See [simulink_blocks.md](simulink_blocks.md) for block-level detail and [theory.md](theory.md) for the underlying equations.

## Rebuilding the Model

The `.slx` file is generated from `buildVFDModel.m`. It is rebuilt automatically when:

- The model file does not exist
- `setupProject(true)` or `runVFD()` is called with rebuild requested
- `buildVFDModel.m` is newer than the existing `.slx`

To force a rebuild:

```matlab
setupProject(true)
```

## Solver Notes

The model uses a **global implicit solver** (`ode23tb`) with `MaxStep = 1e-6` s. A local fixed-step solver cannot reliably resolve 5 kHz IGBT switching in this network. The `Solver Configuration` block disables the local solver for this reason.

PWM is intentionally **disabled for the first 0.2 s** (`pwm_enable_time`) so the 720 mF DC bus can precharge before SPWM starts.

## Documentation

- [simulink_blocks.md](simulink_blocks.md) — Simulink and Simscape blocks, signal flow, and subsystem internals
- [theory.md](theory.md) — Power electronics theory, SPWM equations, and component models

## License

This project is provided for educational and simulation purposes.
