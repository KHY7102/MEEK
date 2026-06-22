function simOut = runSimulation(fOutHz)
%RUNSIMULATION Run the single-phase VFD model.
%   simOut = runSimulation()       % uses params.inverter.f_out (default 50 Hz)
%   simOut = runSimulation(25)     % override output frequency to 25 Hz

    projectRoot = fileparts(fileparts(mfilename('fullpath')));
    cd(projectRoot);
    setupProject(false);

    initParameters();
    params = evalin('base', 'params');

    if nargin >= 1 && ~isempty(fOutHz)
        params.inverter.f_out = fOutHz;
    end
    assignin('base', 'params', params);
    assignin('base', 'f_out', params.inverter.f_out);

    modelName = 'VFD_SinglePhase';
    if ~bdIsLoaded(modelName)
        load_system(fullfile(projectRoot, 'models', [modelName '.slx']));
    end

    set_param(modelName, ...
        'StopTime', num2str(params.solver.StopTime), ...
        'Solver', params.solver.Solver, ...
        'MaxStep', num2str(params.solver.MaxStep));

    set_param([modelName '/Inverter/Vsin'], ...
        'Frequency', sprintf('2*pi*%g', params.inverter.f_out), ...
        'Amplitude', num2str(params.inverter.mod_idx));

    fprintf('Simulating %s: f_out = %.1f Hz, StopTime = %.2f s\n', ...
        modelName, evalin('base', 'f_out'), params.solver.StopTime);

    simOut = sim(modelName);

    logVFDResults(simOut, params);
    plotVFDResults(simOut, params);
end
