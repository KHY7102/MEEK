function params = initParameters()
%INITPARAMETERS Parameters for single-phase VFD Simulink model.
%   Returns struct with supply, DC link, inverter, load, and solver settings.

    %% AC supply (single-phase utility)
    params.supply.V_ac_rms = 220;       % V RMS
    params.supply.f_grid   = 50;        % Hz

    %% Rectifier (720 mF cap -> narrow charge pulses; keep Ron low)
    params.rectifier.Vf  = 0.6;         % V forward drop per diode
    params.rectifier.Ron = 0.001;      % Ohm on-state (library default 0.3 Ω is too lossy)

    %% DC link
    params.dclink.C_dc = 720e-3;        % F
    params.dclink.L_dc = 2e-3;          % H DC choke (widens diode conduction angle)
    params.dclink.R_series = 0.01;      % Ohm inrush / wiring resistance
    params.dclink.V_init = 220 * sqrt(2) - 2 * params.rectifier.Vf; % ~309.9 V at idle

    %% Inverter / SPWM
    params.inverter.f_pwm    = 5000;    % Hz carrier
    params.inverter.f_out    = 50;      % Hz output (adjustable: 10, 25, 50, 60)
    params.inverter.mod_idx  = 0.9;     % SPWM modulation index
    params.inverter.V_gate   = 15;      % V IGBT gate ON level
    params.inverter.deadtime = 1e-6;    % s (reserved for future dead-time logic)
    params.inverter.pwm_enable_time = 0.2; % s DC-bus settle before SPWM (720 mF precharge)

    %% Load (RL default)
    params.load.R = 50;                 % Ohm
    params.load.L = 20e-3;              % H
    params.load.use_inductance = true;

    %% Solver / simulation
    params.solver.StopTime = 1.0;       % s
    params.solver.Solver   = 'ode23tb';
    params.solver.MaxStep  = 1e-6;      % s
    params.solver.RelTol   = 1e-4;
    params.solver.AbsTol   = 1e-6;

    %% Plot window (seconds of data shown on x-axis; ~4 AC cycles at 50 Hz)
    params.plot.window_sec = 4 / params.supply.f_grid;
    params.plot.ylim_ac = [-400 400];   % bipolar AC / inverter (V)
    params.plot.ylim_dc = [0 400];      % rectifier / DC link (V)
    params.plot.inverter_zoom_sec = 2e-3;   % PWM detail window (s)
    params.plot.show_fundamental = true;    % overlay filtered fundamental on inverter
    params.plot.fundamental_color = [1 0.45 0]; % orange

    assignin('base', 'params', params);
    assignin('base', 'f_out', params.inverter.f_out);
end
