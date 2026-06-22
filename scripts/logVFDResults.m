function logVFDResults(simOut, params)
%LOGVFDRESULTS Print simulation settings and measurement data to the command window.

    if nargin < 2
        params = evalin('base', 'params');
    end

    sigNames = {'V_input_AC','V_rectifier','V_dclink','V_inverter_AC'};
    labels = {
        'Input AC Voltage (V_input_AC)'
        'Rectifier Output Voltage (V_rectifier)'
        'DC Link Capacitor Voltage (V_dclink)'
        'Inverter Output Voltage (V_inverter_AC)'
    };

    printHeader(params);
    printSignalSummaries(simOut, sigNames, labels);
    printSignalTimeSeries(simOut, sigNames, labels);
    printSimOutputInfo(simOut);
end

function printHeader(params)
    fprintf('\n');
    fprintf('================================================================\n');
    fprintf(' VFD Single-Phase Simulation Results\n');
    fprintf('================================================================\n');
    fprintf(' AC supply      : %.1f V RMS, %.1f Hz\n', params.supply.V_ac_rms, params.supply.f_grid);
    fprintf(' DC link cap    : %.3f F, L_dc = %.1f mH (init %.1f V)\n', ...
        params.dclink.C_dc, params.dclink.L_dc * 1e3, params.dclink.V_init);
    fprintf(' Inverter       : f_out = %.1f Hz, f_pwm = %.0f Hz, m = %.2f\n', ...
        params.inverter.f_out, params.inverter.f_pwm, params.inverter.mod_idx);
    fprintf(' Load           : R = %.1f Ohm', params.load.R);
    if params.load.use_inductance
        fprintf(', L = %.1f mH (RL)\n', params.load.L * 1e3);
    else
        fprintf(' (R only)\n');
    end
    fprintf(' Solver         : %s, StopTime = %.3f s, MaxStep = %.1e s\n', ...
        params.solver.Solver, params.solver.StopTime, params.solver.MaxStep);
    fprintf('----------------------------------------------------------------\n');
end

function printSignalSummaries(simOut, sigNames, labels)
    fprintf('\n--- Signal Summary (full simulation) ---\n');
    fprintf('%-36s %8s %8s %8s %8s %8s %8s %10s\n', ...
        'Signal', 'N', 'Min', 'Max', 'Mean', 'RMS', 'Std', 'Final');
    fprintf('%s\n', repmat('-', 1, 98));

    for k = 1:numel(sigNames)
        [t, y] = getVFDSignal(simOut, sigNames{k});
        if isempty(t) || isempty(y)
            fprintf('%-36s  (no data logged)\n', sigNames{k});
            continue;
        end
        fprintf('%-36s %8d %8.2f %8.2f %8.2f %8.2f %8.2f %10.2f\n', ...
            sigNames{k}, numel(y), min(y), max(y), mean(y), rms(y), std(y), y(end));
    end

    fprintf('\n--- Steady-State Window (last 20 ms) ---\n');
    fprintf('%-36s %8s %8s %8s\n', 'Signal', 'Mean', 'Peak', 'RMS');
    fprintf('%s\n', repmat('-', 1, 64));
    for k = 1:numel(sigNames)
        [t, y] = getVFDSignal(simOut, sigNames{k});
        if isempty(t) || isempty(y)
            continue;
        end
        idx = t >= max(t) - 0.02;
        seg = y(idx);
        fprintf('%-36s %8.2f %8.2f %8.2f\n', ...
            sigNames{k}, mean(seg), max(abs(seg)), rms(seg));
    end
end

function printSignalTimeSeries(simOut, sigNames, labels)
    maxRows = 50;

    for k = 1:numel(sigNames)
        [t, y] = getVFDSignal(simOut, sigNames{k});
        if isempty(t) || isempty(y)
            continue;
        end

        n = numel(t);
        if n <= maxRows
            idx = 1:n;
        else
            idx = unique(round(linspace(1, n, maxRows)));
        end

        fprintf('\n--- %s ---\n', labels{k});
        fprintf('Total samples: %d | Showing %d rows (evenly spaced in time)\n', n, numel(idx));
        fprintf('%12s %12s\n', 'Time (s)', 'Voltage (V)');
        fprintf('%s\n', repmat('-', 1, 26));
        for j = 1:numel(idx)
            i = idx(j);
            fprintf('%12.6f %12.4f\n', t(i), y(i));
        end
    end
end

function printSimOutputInfo(simOut)
    fprintf('\n--- Simulation Output ---\n');
    if isprop(simOut, 'SimulationMetadata')
        try
            md = simOut.SimulationMetadata;
            fprintf('Stop time      : %.6f s\n', md.TimingInfo.StopTime);
            fprintf('Execution time : %.3f s\n', md.TimingInfo.ExecutionElapsedWallClock);
        catch
        end
    end
    if isprop(simOut, 'tout') && ~isempty(simOut.tout)
        fprintf('tout samples   : %d\n', numel(simOut.tout));
    end

    logged = {'V_input_AC','V_rectifier','V_dclink','V_inverter_AC'};
    fprintf('Logged signals : ');
    for k = 1:numel(logged)
        [t, y] = getVFDSignal(simOut, logged{k});
        if ~isempty(y)
            fprintf('%s ', logged{k});
        end
    end
    fprintf('\n');
    fprintf('Full arrays available in simOut (e.g. simOut.get(''V_dclink''))\n');
    fprintf('================================================================\n\n');
end
