# Theory and Equations — Single-Phase VFD Simulation

This document explains the electrical theory, control method, and governing equations behind the `VFD_SinglePhase` model. Default numerical values refer to `scripts/initParameters.m`.

---

## 1. System Overview

A Variable Frequency Drive (VFD) controls the speed of an AC motor by varying the frequency and voltage of the supply. This project models the **power stage** of a single-phase VFD:

1. **AC input** — utility voltage
2. **Rectifier** — AC to DC conversion
3. **DC link** — energy storage and filtering
4. **Inverter** — DC to variable-frequency AC (PWM)
5. **Load** — represented as an RL impedance (motor surrogate)

The control objective is to produce an AC output at frequency \(f_{out}\) with controllable amplitude via the **modulation index** \(m\).

---

## 2. AC Supply

The grid is modeled as an ideal sinusoidal voltage source:

\[
v_{ac}(t) = V_{peak}\sin(2\pi f_{grid} t)
\]

where:

\[
V_{peak} = V_{ac,rms}\sqrt{2}
\]

**Defaults:** \(V_{ac,rms} = 220\) V, \(f_{grid} = 50\) Hz → \(V_{peak} \approx 311\) V.

---

## 3. Full-Wave Rectifier

### 3.1 Topology

A four-diode bridge rectifies the AC input regardless of polarity. Each diode is modeled with:

- Forward voltage drop \(V_f\) when conducting
- On-resistance \(R_{on}\) when conducting
- Infinite resistance when reverse-biased

### 3.2 Average DC Voltage (Ideal)

For an ideal full-wave rectifier (no drops, no ripple):

\[
V_{dc,avg} \approx \frac{2 V_{peak}}{\pi} \approx 0.637 \, V_{peak}
\]

With diode drops (\(2 V_f\) for two conducting diodes in series):

\[
V_{dc,avg} \approx \frac{2 V_{peak}}{\pi} - 2 V_f
\]

**Default estimate:** \(V_{init} = 220\sqrt{2} - 2(0.6) \approx 309.9\) V.

### 3.3 Ripple Frequency

Full-wave rectification doubles the ripple frequency:

\[
f_{ripple} = 2 f_{grid} = 100 \text{ Hz}
\]

### 3.4 Conduction Behavior

With a large capacitor, diode conduction occurs in **narrow pulses** near AC voltage peaks. The series DC choke \(L_{dc}\) widens the conduction angle and limits peak diode current:

\[
v_{rect}(t) = |v_{ac}(t)| - 2V_f \quad \text{(when diodes conduct)}
\]

Measured as `V_rectifier` — pulsating DC before significant capacitive smoothing.

---

## 4. DC Link

### 4.1 Circuit

The DC link is a **series R–L filter** feeding a **shunt capacitor**:

\[
\text{Rectifier} \rightarrow R_{series} \rightarrow L_{dc} \rightarrow C_{dc}
\]

### 4.2 Capacitor Dynamics

The capacitor voltage \(v_C\) (logged as `V_dclink`) follows:

\[
C_{dc} \frac{dv_C}{dt} = i_{in} - i_{load}
\]

where \(i_{in}\) is current from the rectifier through \(R_{series}\) and \(L_{dc}\), and \(i_{load}\) is current drawn by the inverter.

### 4.3 Inductor Voltage

\[
v_{L_{dc}} = L_{dc} \frac{di}{dt}
\]

The choke opposes rapid current changes, reducing stress on diodes and the capacitor during charge/discharge.

### 4.4 Steady-State Bus Voltage

With a large \(C_{dc} = 720\) mF and moderate load, the DC bus settles near:

\[
V_{dc} \approx \frac{2 V_{peak}}{\pi} - 2V_f - I_{load} R_{series}
\]

Ripple amplitude depends on load current and capacitor size:

\[
\Delta V_{dc} \approx \frac{I_{load}}{2 f_{ripple} \, C_{dc}}
\]

(order-of-magnitude for continuous conduction; actual ripple is smaller with pulse charging).

### 4.5 Precharge

PWM is disabled for \(t < 0.2\) s (`pwm_enable_time`) so the inverter does not load the bus while the 720 mF capacitor charges through the rectifier.

---

## 5. H-Bridge Inverter

### 5.1 Topology

Four switches (IGBTs `Q1`–`Q4`) form an H-bridge:

- **Leg A:** `Q1` (high side), `Q2` (low side) → AC positive terminal
- **Leg B:** `Q3` (high side), `Q4` (low side) → AC negative terminal

Anti-parallel diodes provide freewheeling paths when inductive load current must continue after IGBT turn-off.

### 5.2 Pole Voltages

Define leg voltages relative to DC negative:

\[
v_A = \begin{cases} V_{dc} & Q1 \text{ ON} \\ 0 & Q2 \text{ ON} \end{cases}, \quad
v_B = \begin{cases} V_{dc} & Q3 \text{ ON} \\ 0 & Q4 \text{ ON} \end{cases}
\]

Output voltage across the load:

\[
v_{out} = v_A - v_B
\]

| Q1 | Q2 | Q3 | Q4 | \(v_{out}\) |
|----|----|----|-----|-------------|
| ON | OFF | OFF | ON | \(+V_{dc}\) |
| OFF | ON | ON | OFF | \(-V_{dc}\) |

(Other combinations are forbidden in practice due to shoot-through; this model uses complementary leg switching via SPWM.)

---

## 6. Sinusoidal PWM (SPWM)

### 6.1 Principle

SPWM compares a **modulating sine** to a **triangular carrier**. When the sine exceeds the carrier, the positive half-bridge pattern is selected; otherwise the negative pattern.

**Modulating signal:**

\[
v_{mod}(t) = m \sin(2\pi f_{out} t)
\]

**Carrier (triangular, period \(T_{pwm}\)):**

\[
v_{tri}(t) \in [-1, +1], \quad f_{pwm} = \frac{1}{T_{pwm}}
\]

**Switching rule (positive half):**

\[
v_{mod}(t) > v_{tri}(t) \Rightarrow Q1, Q4 \text{ ON}
\]

**Switching rule (negative half):**

\[
v_{mod}(t) \leq v_{tri}(t) \Rightarrow Q2, Q3 \text{ ON}
\]

**Defaults:** \(f_{pwm} = 5000\) Hz, \(m = 0.9\), \(f_{out} = 50\) Hz.

### 6.2 Modulation Index

\[
m = \frac{V_{mod,peak}}{V_{tri,peak}} \in [0, 1]
\]

For SPWM in the linear range (\(m \leq 1\)), the **fundamental component** of the output voltage (before filtering) is approximately:

\[
V_{out,1,rms} \approx m \cdot \frac{V_{dc}}{\sqrt{2}}
\]

Peak fundamental:

\[
V_{out,1,peak} \approx m \cdot V_{dc}
\]

### 6.3 Harmonic Content

The PWM waveform contains the fundamental at \(f_{out}\) plus sidebands clustered around multiples of \(f_{pwm}\):

\[
f_{harm} = f_{out} \pm k \, f_{pwm}, \quad k = 1, 2, 3, \ldots
\]

An RL load acts as a low-pass filter, attenuating high-frequency harmonics so load current is nearly sinusoidal.

### 6.4 Gate Voltage

IGBT gates receive \(V_{ge} = 15\) V when ON, 0 V when OFF:

\[
V_{gate} = V_{ge} \cdot s_{pwm}, \quad s_{pwm} \in \{0, 1\}
\]

---

## 7. Load Model

### 7.1 RL Impedance

Series resistance \(R\) and inductance \(L\):

\[
Z(j\omega) = R + j\omega L
\]

**Defaults:** \(R = 50\) Ω, \(L = 20\) mH.

At \(f_{out} = 50\) Hz:

\[
\omega L = 2\pi \cdot 50 \cdot 0.02 \approx 6.28 \text{ Ω}
\]

\[
|Z| = \sqrt{50^2 + 6.28^2} \approx 50.4 \text{ Ω}
\]

### 7.2 Differential Equation

\[
v_{out}(t) = R \, i_L(t) + L \frac{di_L}{dt}
\]

In steady state, current lags voltage by:

\[
\phi = \arctan\left(\frac{\omega L}{R}\right) \approx 7.2°
\]

### 7.3 Power

\[
P = I_{rms}^2 R, \quad Q = I_{rms}^2 \omega L
\]

---

## 8. Fundamental Component Extraction

Post-processing (`plotVFDResults.m`) fits the fundamental by **least-squares regression** on the steady-state window:

\[
v_{fund}(t) = a \sin(2\pi f_{out} t) + b \cos(2\pi f_{out} t)
\]

Coefficients \((a, b)\) minimize \(\sum (v_{pwm}(t_i) - v_{fund}(t_i))^2\) over the plotted time window.

Equivalent amplitude and phase:

\[
V_{1,peak} = \sqrt{a^2 + b^2}, \quad \phi = \arctan\left(\frac{b}{a}\right)
\]

`filterFundamental.m` provides an alternative **4th-order Butterworth low-pass** filter with cutoff \(f_c = 1.5 f_{out}\) and zero-phase `filtfilt` — useful when a filtered trace rather than a sine fit is needed.

---

## 9. Solver and Time-Stepping

The Simscape network is a system of **differential-algebraic equations (DAEs)** combining:

- Capacitor: \(i = C \, dv/dt\)
- Inductor: \(v = L \, di/dt\)
- Switching: discontinuous conductances when IGBTs/diodes change state

**Solver:** `ode23tb` (implicit trapezoidal rule with backward differentiation) — suited to **stiff** problems from fast switching.

**MaxStep:** \(10^{-6}\) s — resolves PWM period \(T_{pwm} = 200\) μs with sufficient samples per cycle.

**Tolerances:** `RelTol = 1e-4`, `AbsTol = 1e-6`.

---

## 10. Key Relationships Summary

| Quantity | Equation / Value |
|----------|------------------|
| AC peak voltage | \(V_{peak} = V_{rms}\sqrt{2}\) |
| Ideal rectified DC | \(V_{dc} \approx 2V_{peak}/\pi\) |
| Ripple frequency | \(f_{ripple} = 2 f_{grid}\) |
| PWM period | \(T_{pwm} = 1/f_{pwm}\) |
| Modulating wave | \(v_{mod} = m\sin(2\pi f_{out} t)\) |
| Fundamental output (SPWM) | \(V_{1,peak} \approx m \cdot V_{dc}\) |
| Load impedance | \(Z = R + j\omega L\) |
| Capacitor | \(i_C = C \, dv_C/dt\) |
| Inductor | \(v_L = L \, di/dt\) |

---

## 11. Expected Waveform Behavior

| Signal | Expected shape |
|--------|----------------|
| `V_input_AC` | Pure 50 Hz sine, ±311 V peak |
| `V_rectifier` | Full-wave rectified pulses, 100 Hz ripple envelope |
| `V_dclink` | Near-constant DC ~310 V with small 100 Hz ripple |
| `V_inverter_AC` | PWM switching between ±\(V_{dc}\); fundamental sine at \(f_{out}\) visible after filtering or in the load current |

After \(t = 0.2\) s, SPWM produces variable-frequency AC. Changing `f_out` (e.g. `runVFD(25)`) scales the fundamental period while \(f_{pwm}\) remains fixed at 5 kHz.

---

## 12. Limitations of This Model

- **Ideal switches** — no dead time, switching losses, or detailed IGBT physics (beyond ideal on/off).
- **No motor model** — load is passive RL, not a rotating machine with back-EMF.
- **No input filter or EMI components** — grid is an ideal source.
- **No closed-loop control** — \(f_{out}\) and \(m\) are open-loop parameters.
- **Single phase** — not a three-phase VFD topology.

These simplifications keep the model focused on power-stage waveforms and SPWM behavior for education and analysis.

---

## References

- Mohan, Undeland, Robbins — *Power Electronics: Converters, Applications, and Design*
- Bose — *Power Electronics and Motor Drives*
- MathWorks Simscape Electrical documentation: [IGBT](https://www.mathworks.com/help/ee/ref/igbt.html), [Diode](https://www.mathworks.com/help/ee/ref/diode.html)
