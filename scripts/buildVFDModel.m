function buildVFDModel()
%BUILDVFDMODEL Create modular single-phase VFD Simulink model (Simscape Electrical).

    projectRoot = fileparts(fileparts(mfilename('fullpath')));
    modelDir = fullfile(projectRoot, 'models');
    if ~exist(modelDir, 'dir')
        mkdir(modelDir);
    end

    initParameters();
    params = evalin('base', 'params');

    modelName = 'VFD_SinglePhase';
    modelFile = fullfile(modelDir, [modelName '.slx']);

    if bdIsLoaded(modelName)
        close_system(modelName, 0);
    end
    if exist(modelFile, 'file')
        delete(modelFile);
    end

    loadSimscapeLibraries();

    new_system(modelName);
    open_system(modelName);

    set_param(modelName, ...
        'Solver', params.solver.Solver, ...
        'StopTime', num2str(params.solver.StopTime), ...
        'MaxStep', num2str(params.solver.MaxStep), ...
        'RelTol', num2str(params.solver.RelTol), ...
        'AbsTol', num2str(params.solver.AbsTol), ...
        'SaveFormat', 'Dataset');

    buildACSourceSubsystem(modelName, params);
    buildRectifierSubsystem(modelName, params);
    buildDCLinkSubsystem(modelName, params);
    buildInverterSubsystem(modelName, params);
    buildLoadSubsystem(modelName, params);
    buildMeasurementsSubsystem(modelName, params);
    buildScopeDashboard(modelName);
    addRootInfrastructure(modelName);
    wireTopLevel(modelName, params);

    save_system(modelName, modelFile);
    fprintf('Model saved to %s\n', modelFile);
end

%% --- Library helpers ---

function loadSimscapeLibraries()
    load_system('fl_lib');
    load_system('ee_lib');
    load_system('nesl_utility');
end

function bp = libBlock(name)
    pairs = {
        'Solver Configuration',  'nesl_utility/Solver Configuration'
        'Simulink-PS Converter',   'nesl_utility/Simulink-PS Converter'
        'PS-Simulink Converter',   'nesl_utility/PS-Simulink Converter'
        'Electrical Reference',    'fl_lib/Electrical/Electrical Elements/Electrical Reference'
        'AC Voltage Source',       'fl_lib/Electrical/Electrical Sources/AC Voltage Source'
        'Resistor',                'fl_lib/Electrical/Electrical Elements/Resistor'
        'Inductor',                'fl_lib/Electrical/Electrical Elements/Inductor'
        'Diode',                   'fl_lib/Electrical/Electrical Elements/Diode'
        'Capacitor',               'fl_lib/Electrical/Electrical Elements/Capacitor'
        'IGBT',                    'ee_lib/Semiconductors & Converters/IGBT (Ideal, Switching)'
        'Voltage Sensor',          'fl_lib/Electrical/Electrical Sensors/Voltage Sensor'
        'Connection Port',         'nesl_utility/Connection Port'
    };
    bp = '';
    for i = 1:size(pairs, 1)
        if strcmp(pairs{i, 1}, name) && blockExists(pairs{i, 2})
            bp = pairs{i, 2};
            return;
        end
    end
    error('Block not found: %s', name);
end

function tf = blockExists(blockPath)
    try
        get_param(blockPath, 'BlockType');
        tf = true;
    catch
        tf = false;
    end
end

function pos = blkPos(x, y, w, h)
    if nargin < 4
        w = 30; h = 30;
    end
    pos = [x y x+w y+h];
end

function addConnPort(sub, name, side, idx)
    portPath = [sub '/' name];
    add_block(libBlock('Connection Port'), portPath, 'Position', blkPos(20, 20 + 40*(idx-1), 20, 20));
    set_param(portPath, 'Side', side);
end

function addSimOutPort(sub, name, idx, x)
    if nargin < 4
        x = 500;
    end
    add_block('simulink/Sinks/Out1', [sub '/' name], ...
        'Position', blkPos(x, 20 + 35*(idx-1), 30, 14));
    set_param([sub '/' name], 'Port', num2str(idx));
end

function addSimInPort(sub, name, idx, y)
    if nargin < 4
        y = 20 + 35*(idx-1);
    end
    add_block('simulink/Sources/In1', [sub '/' name], ...
        'Position', blkPos(20, y, 30, 14));
    set_param([sub '/' name], 'Port', num2str(idx));
end

function prepSubsystem(sub)
    open_system(sub);
    delete_line(sub, 'In1/1', 'Out1/1');
    delete_block([sub '/In1']);
    delete_block([sub '/Out1']);
end

%% --- Subsystem builders ---

function buildACSourceSubsystem(mdl, p)
    sub = [mdl '/AC_Source'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, ...
        'Position', [80 60 180 140], 'BackgroundColor', 'cyan');
    prepSubsystem(sub);

    addConnPort(sub, 'ACp', 'right', 1);
    addConnPort(sub, 'ACn', 'right', 2);

    add_block(libBlock('Electrical Reference'), [sub '/Gnd'], 'Position', blkPos(120, 120, 30, 30));
    add_block(libBlock('AC Voltage Source'), [sub '/ACSrc'], 'Position', blkPos(80, 50, 40, 30));
    set_param([sub '/ACSrc'], ...
        'amp', num2str(p.supply.V_ac_rms * sqrt(2)), ...
        'frequency', num2str(p.supply.f_grid));

    add_line(sub, 'ACSrc/RConn1', 'ACp/RConn1', 'autorouting', 'on');
    add_line(sub, 'ACSrc/LConn1', 'Gnd/LConn1', 'autorouting', 'on');
    add_line(sub, 'Gnd/LConn1', 'ACn/RConn1', 'autorouting', 'on');
end

function buildRectifierSubsystem(mdl, p)
    sub = [mdl '/Rectifier'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, ...
        'Position', [220 60 340 160], 'BackgroundColor', 'yellow');
    prepSubsystem(sub);

    addConnPort(sub, 'ACp', 'left', 1);
    addConnPort(sub, 'ACn', 'left', 2);
    addConnPort(sub, 'DCp', 'right', 1);
    addConnPort(sub, 'DCn', 'right', 2);

    for k = 1:4
        add_block(libBlock('Diode'), [sub '/D' num2str(k)], 'Position', blkPos(120, 20 + 35*(k-1)));
        set_param([sub '/D' num2str(k)], ...
            'Vf', num2str(p.rectifier.Vf), ...
            'Ron', num2str(p.rectifier.Ron));
    end

    add_line(sub, 'ACp/RConn1', 'D1/LConn1', 'autorouting', 'on');
    add_line(sub, 'ACp/RConn1', 'D4/RConn1', 'autorouting', 'on');
    add_line(sub, 'ACn/RConn1', 'D2/LConn1', 'autorouting', 'on');
    add_line(sub, 'ACn/RConn1', 'D3/RConn1', 'autorouting', 'on');
    add_line(sub, 'D1/RConn1', 'D2/RConn1', 'autorouting', 'on');
    add_line(sub, 'D1/RConn1', 'DCp/RConn1', 'autorouting', 'on');
    add_line(sub, 'D3/LConn1', 'D4/LConn1', 'autorouting', 'on');
    add_line(sub, 'D3/LConn1', 'DCn/RConn1', 'autorouting', 'on');
end

function buildDCLinkSubsystem(mdl, p)
    sub = [mdl '/DC_Link'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, ...
        'Position', [380 60 480 140], 'BackgroundColor', 'green');
    prepSubsystem(sub);

    addConnPort(sub, 'DCp_in', 'left', 1);
    addConnPort(sub, 'DCn_in', 'left', 2);
    addConnPort(sub, 'DCp', 'right', 1);
    addConnPort(sub, 'DCn', 'right', 2);

    add_block(libBlock('Resistor'), [sub '/Rseries'], 'Position', blkPos(80, 50, 40, 30));
    set_param([sub '/Rseries'], 'R', num2str(p.dclink.R_series));
    add_block(libBlock('Inductor'), [sub '/Ldc'], 'Position', blkPos(120, 50, 40, 30));
    set_param([sub '/Ldc'], 'L', num2str(p.dclink.L_dc));
    add_block(libBlock('Capacitor'), [sub '/Cap'], 'Position', blkPos(170, 50, 40, 30));
    set_param([sub '/Cap'], ...
        'C', num2str(p.dclink.C_dc), ...
        'vc_specify', 'on', ...
        'vc', num2str(p.dclink.V_init));

    add_line(sub, 'DCp_in/RConn1', 'Rseries/LConn1', 'autorouting', 'on');
    add_line(sub, 'Rseries/RConn1', 'Ldc/LConn1', 'autorouting', 'on');
    add_line(sub, 'Ldc/RConn1', 'Cap/LConn1', 'autorouting', 'on');
    add_line(sub, 'Cap/LConn1', 'DCp/RConn1', 'autorouting', 'on');
    add_line(sub, 'DCn_in/RConn1', 'Cap/RConn1', 'autorouting', 'on');
    add_line(sub, 'Cap/RConn1', 'DCn/RConn1', 'autorouting', 'on');
end

function buildInverterSubsystem(mdl, p)
    sub = [mdl '/Inverter'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, ...
        'Position', [520 40 720 320], 'BackgroundColor', 'orange');
    prepSubsystem(sub);

    addConnPort(sub, 'DCp', 'left', 1);
    addConnPort(sub, 'DCn', 'left', 2);
    addConnPort(sub, 'ACp', 'right', 1);
    addConnPort(sub, 'ACn', 'right', 2);

    add_block('simulink/Sources/Constant', [sub '/Vge'], ...
        'Position', blkPos(420, 200, 30, 20), 'Value', num2str(p.inverter.V_gate));

    gateNames = {'G1','G2','G3','G4'};
    for k = 1:4
        add_block('simulink/Math Operations/Product', [sub '/Pg' gateNames{k}], ...
            'Position', blkPos(360, 25 + 35*(k-1), 30, 30), 'Inputs', '2');
        add_block(libBlock('Simulink-PS Converter'), [sub '/PS' gateNames{k}], ...
            'Position', blkPos(430, 25 + 35*(k-1), 40, 20));
        set_param([sub '/PS' gateNames{k}], ...
            'Unit', 'V', ...
            'InputFilterTimeConstant', '0', ...
            'FilteringAndDerivatives', 'zero');
        add_line(sub, 'Vge/1', ['Pg' gateNames{k} '/2'], 'autorouting', 'on');
    end

    igbtNames = {'Q1','Q2','Q3','Q4'};
    for k = 1:4
        add_block(libBlock('IGBT'), [sub '/' igbtNames{k}], ...
            'Position', blkPos(520, 20 + 40*(k-1)));
        set_param([sub '/' igbtNames{k}], ...
            'thermal_loss_option', 'ee.enum.converters.thermalLossOption.noLossData');
        add_block(libBlock('Diode'), [sub '/D' igbtNames{k}], ...
            'Position', blkPos(580, 20 + 40*(k-1)));
    end

    for k = 1:4
        cmd = gateNames{k};
        add_line(sub, ['Pg' cmd '/1'], ['PS' cmd '/1'], 'autorouting', 'on');
        add_line(sub, ['PS' cmd '/RConn1'], [igbtNames{k} '/LConn1'], 'autorouting', 'on');
        add_line(sub, [igbtNames{k} '/RConn1'], ['D' igbtNames{k} '/RConn1'], 'autorouting', 'on');
        add_line(sub, [igbtNames{k} '/RConn2'], ['D' igbtNames{k} '/LConn1'], 'autorouting', 'on');
    end

    addSPWMToInverter(sub, p);

    add_line(sub, 'DCp/RConn1', 'Q1/RConn1', 'autorouting', 'on');
    add_line(sub, 'Q1/RConn2', 'Q2/RConn1', 'autorouting', 'on');
    add_line(sub, 'Q2/RConn2', 'DCn/RConn1', 'autorouting', 'on');
    add_line(sub, 'Q1/RConn2', 'ACp/RConn1', 'autorouting', 'on');

    add_line(sub, 'DCp/RConn1', 'Q3/RConn1', 'autorouting', 'on');
    add_line(sub, 'Q3/RConn2', 'Q4/RConn1', 'autorouting', 'on');
    add_line(sub, 'Q4/RConn2', 'DCn/RConn1', 'autorouting', 'on');
    add_line(sub, 'Q3/RConn2', 'ACn/RConn1', 'autorouting', 'on');
end

function addSPWMToInverter(sub, p)
    Tpwm = 1 / p.inverter.f_pwm;
    add_block('simulink/Sources/Repeating Sequence', [sub '/TriCarrier'], ...
        'Position', blkPos(40, 220, 80, 30));
    set_param([sub '/TriCarrier'], ...
        'rep_seq_t', sprintf('[0 %g %g]', Tpwm/2, Tpwm), ...
        'rep_seq_y', '[1 -1 1]');

    add_block('simulink/Sources/Sine Wave', [sub '/Vsin'], ...
        'Position', blkPos(40, 170, 60, 30));
    set_param([sub '/Vsin'], ...
        'Amplitude', num2str(p.inverter.mod_idx), ...
        'Frequency', '2*pi*f_out', ...
        'Phase', '0', ...
        'SampleTime', '0');

    add_block('simulink/Sources/Clock', [sub '/Clock'], 'Position', blkPos(40, 260, 30, 20));
    add_block('simulink/Sources/Constant', [sub '/EnTime'], 'Position', blkPos(40, 290, 30, 20), ...
        'Value', num2str(p.inverter.pwm_enable_time));
    add_block('simulink/Logic and Bit Operations/Relational Operator', [sub '/PwmEn'], ...
        'Position', blkPos(120, 275, 30, 30), 'Operator', '>=');
    add_block('simulink/Logic and Bit Operations/Relational Operator', [sub '/PosHalf'], ...
        'Position', blkPos(160, 200, 30, 30), 'Operator', '>');
    add_block('simulink/Logic and Bit Operations/Logical Operator', [sub '/NegHalf'], ...
        'Position', blkPos(210, 230, 30, 30), 'Operator', 'NOT', 'Inputs', '1');
    add_block('simulink/Logic and Bit Operations/Logical Operator', [sub '/EnPosLogic'], ...
        'Position', blkPos(260, 200, 30, 30), 'Operator', 'AND', 'Inputs', '2');
    add_block('simulink/Logic and Bit Operations/Logical Operator', [sub '/EnNegLogic'], ...
        'Position', blkPos(260, 240, 30, 30), 'Operator', 'AND', 'Inputs', '2');
    add_block('simulink/Signal Attributes/Data Type Conversion', [sub '/DblPos'], ...
        'Position', blkPos(310, 200, 40, 20), 'OutDataTypeStr', 'double');
    add_block('simulink/Signal Attributes/Data Type Conversion', [sub '/DblNeg'], ...
        'Position', blkPos(310, 240, 40, 20), 'OutDataTypeStr', 'double');

    add_line(sub, 'Vsin/1', 'PosHalf/1', 'autorouting', 'on');
    add_line(sub, 'TriCarrier/1', 'PosHalf/2', 'autorouting', 'on');
    add_line(sub, 'PosHalf/1', 'NegHalf/1', 'autorouting', 'on');
    add_line(sub, 'Clock/1', 'PwmEn/1', 'autorouting', 'on');
    add_line(sub, 'EnTime/1', 'PwmEn/2', 'autorouting', 'on');
    add_line(sub, 'PwmEn/1', 'EnPosLogic/1', 'autorouting', 'on');
    add_line(sub, 'PosHalf/1', 'EnPosLogic/2', 'autorouting', 'on');
    add_line(sub, 'PwmEn/1', 'EnNegLogic/1', 'autorouting', 'on');
    add_line(sub, 'NegHalf/1', 'EnNegLogic/2', 'autorouting', 'on');

    add_line(sub, 'EnPosLogic/1', 'DblPos/1', 'autorouting', 'on');
    add_line(sub, 'EnNegLogic/1', 'DblNeg/1', 'autorouting', 'on');
    add_line(sub, 'DblPos/1', 'PgG1/1', 'autorouting', 'on');
    add_line(sub, 'DblPos/1', 'PgG4/1', 'autorouting', 'on');
    add_line(sub, 'DblNeg/1', 'PgG2/1', 'autorouting', 'on');
    add_line(sub, 'DblNeg/1', 'PgG3/1', 'autorouting', 'on');
end

function buildLoadSubsystem(mdl, p)
    sub = [mdl '/Load'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, ...
        'Position', [700 60 800 140], 'BackgroundColor', 'magenta');
    prepSubsystem(sub);

    addConnPort(sub, 'ACp', 'left', 1);
    addConnPort(sub, 'ACn', 'left', 2);

    add_block(libBlock('Resistor'), [sub '/Rload'], 'Position', blkPos(120, 40, 40, 30));
    set_param([sub '/Rload'], 'R', num2str(p.load.R));

    if p.load.use_inductance
        add_block(libBlock('Inductor'), [sub '/Lload'], 'Position', blkPos(180, 40, 40, 30));
        set_param([sub '/Lload'], 'L', num2str(p.load.L));
        add_line(sub, 'ACp/RConn1', 'Rload/LConn1', 'autorouting', 'on');
        add_line(sub, 'Rload/RConn1', 'Lload/LConn1', 'autorouting', 'on');
        add_line(sub, 'Lload/RConn1', 'ACn/RConn1', 'autorouting', 'on');
    else
        add_line(sub, 'ACp/RConn1', 'Rload/LConn1', 'autorouting', 'on');
        add_line(sub, 'Rload/RConn1', 'ACn/RConn1', 'autorouting', 'on');
    end
end

function buildMeasurementsSubsystem(mdl, p)
    sub = [mdl '/Measurements'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, ...
        'Position', [80 200 420 380], 'BackgroundColor', 'white');
    prepSubsystem(sub);

    addConnPort(sub, 'ACp', 'left', 1);
    addConnPort(sub, 'ACn', 'left', 2);
    addConnPort(sub, 'Rect_p', 'left', 3);
    addConnPort(sub, 'Rect_n', 'left', 4);
    addConnPort(sub, 'DCL_p', 'left', 5);
    addConnPort(sub, 'DCL_n', 'left', 6);
    addConnPort(sub, 'Inv_p', 'left', 7);
    addConnPort(sub, 'Inv_n', 'left', 8);

    sigNames = {'V_input_AC','V_rectifier','V_dclink','V_inverter_AC'};
    nodes = {'ACp','ACn'; 'Rect_p','Rect_n'; 'DCL_p','DCL_n'; 'Inv_p','Inv_n'};
    for k = 1:4
        add_block(libBlock('Voltage Sensor'), [sub '/Vs' num2str(k)], ...
            'Position', blkPos(120, 20 + 45*(k-1), 30, 30));
        add_block(libBlock('PS-Simulink Converter'), [sub '/SL' num2str(k)], ...
            'Position', blkPos(220, 25 + 45*(k-1), 40, 20));
        set_param([sub '/SL' num2str(k)], 'Unit', 'V');
        add_block('simulink/Sinks/To Workspace', [sub '/Log' num2str(k)], ...
            'Position', blkPos(280, 25 + 45*(k-1), 50, 20));
        set_param([sub '/Log' num2str(k)], ...
            'VariableName', sigNames{k}, ...
            'SaveFormat', 'Timeseries', ...
            'MaxDataPoints', 'inf', ...
            'SampleTime', '-1', ...
            'Decimation', '1');
        addSimOutPort(sub, sigNames{k}, k, 360);
    end

    for k = 1:4
        add_line(sub, [nodes{k,1} '/RConn1'], ['Vs' num2str(k) '/LConn1'], 'autorouting', 'on');
        add_line(sub, [nodes{k,2} '/RConn1'], ['Vs' num2str(k) '/RConn2'], 'autorouting', 'on');
        add_line(sub, ['Vs' num2str(k) '/RConn1'], ['SL' num2str(k) '/LConn1'], 'autorouting', 'on');
        add_line(sub, ['SL' num2str(k) '/1'], ['Log' num2str(k) '/1'], 'autorouting', 'on');
        add_line(sub, ['SL' num2str(k) '/1'], [sigNames{k} '/1'], 'autorouting', 'on');
    end
end

function buildScopeDashboard(mdl)
    sub = [mdl '/Scope_Dashboard'];
    add_block('simulink/Ports & Subsystems/Subsystem', sub, ...
        'Position', [460 200 620 320], 'BackgroundColor', 'lightBlue');
    prepSubsystem(sub);

    sigNames = {'V_input_AC','V_rectifier','V_dclink','V_inverter_AC'};
    scopePath = [sub '/VFD_AllChannels'];
    add_block('simulink/Sinks/Scope', scopePath, ...
        'Position', blkPos(120, 60, 50, 40), ...
        'NumInputPorts', '4', ...
        'OpenAtSimulationStart', 'off');

    for k = 1:4
        addSimInPort(sub, sigNames{k}, k);
        add_line(sub, [sigNames{k} '/1'], ['VFD_AllChannels/' num2str(k)], 'autorouting', 'on');
    end

    labelScopeSignals(sub, sigNames);
    configureScopeLayout(scopePath, sigNames);
end

function labelScopeSignals(sub, sigNames)
    for k = 1:numel(sigNames)
        port = get_param([sub '/' sigNames{k}], 'PortHandles');
        lineH = get_param(port.Outport(1), 'Line');
        if lineH > 0
            set_param(lineH, 'Name', sigNames{k});
        end
    end
end

function configureScopeLayout(scopePath, sigNames)
    try
        cfg = get_param(scopePath, 'ScopeConfiguration');
        cfg.NumInputPorts = numel(sigNames);
        cfg.LayoutDimensions = [1 numel(sigNames)];
        for k = 1:numel(sigNames)
            cfg.DisplayProperty(k).Title = sigNames{k};
        end
        set_param(scopePath, 'ScopeConfiguration', cfg);
    catch
        set_param(scopePath, 'OpenAtSimulationStart', 'off');
    end
end

function addRootInfrastructure(mdl)
    add_block(libBlock('Solver Configuration'), [mdl '/SolverCfg'], 'Position', blkPos(40, 300, 50, 30));
    % Global implicit solver required for multi-kHz PWM gate drive; a local
    % fixed-step solver cannot track 5 kHz IGBT switching in this network.
    set_param([mdl '/SolverCfg'], 'UseLocalSolver', 'off');
    add_block(libBlock('Electrical Reference'), [mdl '/Gnd'], 'Position', blkPos(40, 360, 30, 30));
    add_line(mdl, 'SolverCfg/RConn1', 'Gnd/LConn1', 'autorouting', 'on');
end

function wireTopLevel(mdl, ~)
    % Simscape subsystem boundaries: left-side Connection Ports -> LConn, right-side -> RConn
    add_line(mdl, 'AC_Source/RConn1', 'Rectifier/LConn1', 'autorouting', 'on');
    add_line(mdl, 'AC_Source/RConn2', 'Rectifier/LConn2', 'autorouting', 'on');

    add_line(mdl, 'Rectifier/RConn1', 'DC_Link/LConn1', 'autorouting', 'on');
    add_line(mdl, 'Rectifier/RConn2', 'DC_Link/LConn2', 'autorouting', 'on');

    add_line(mdl, 'DC_Link/RConn1', 'Inverter/LConn1', 'autorouting', 'on');
    add_line(mdl, 'DC_Link/RConn2', 'Inverter/LConn2', 'autorouting', 'on');

    add_line(mdl, 'Inverter/RConn1', 'Load/LConn1', 'autorouting', 'on');
    add_line(mdl, 'Inverter/RConn2', 'Load/LConn2', 'autorouting', 'on');

    add_line(mdl, 'AC_Source/RConn1', 'Measurements/LConn1', 'autorouting', 'on');
    add_line(mdl, 'AC_Source/RConn2', 'Measurements/LConn2', 'autorouting', 'on');
    add_line(mdl, 'Rectifier/RConn1', 'Measurements/LConn3', 'autorouting', 'on');
    add_line(mdl, 'Rectifier/RConn2', 'Measurements/LConn4', 'autorouting', 'on');
    add_line(mdl, 'DC_Link/RConn1', 'Measurements/LConn5', 'autorouting', 'on');
    add_line(mdl, 'DC_Link/RConn2', 'Measurements/LConn6', 'autorouting', 'on');
    add_line(mdl, 'Inverter/RConn1', 'Measurements/LConn7', 'autorouting', 'on');
    add_line(mdl, 'Inverter/RConn2', 'Measurements/LConn8', 'autorouting', 'on');

    add_line(mdl, 'Measurements/1', 'Scope_Dashboard/1', 'autorouting', 'on');
    add_line(mdl, 'Measurements/2', 'Scope_Dashboard/2', 'autorouting', 'on');
    add_line(mdl, 'Measurements/3', 'Scope_Dashboard/3', 'autorouting', 'on');
    add_line(mdl, 'Measurements/4', 'Scope_Dashboard/4', 'autorouting', 'on');

    add_line(mdl, 'Rectifier/RConn2', 'Gnd/LConn1', 'autorouting', 'on');
end
