function setupProject(rebuildModel)
%SETUPPROJECT Prepare the VFD workspace for simulation.
%   setupProject()      adds scripts to path and loads parameters
%   setupProject(true)  also rebuilds VFD_SinglePhase.slx from scripts

    if nargin < 1
        rebuildModel = false;
    end

    projectRoot = fileparts(mfilename('fullpath'));
    scriptsDir = fullfile(projectRoot, 'scripts');
    addpath(scriptsDir);
    cd(projectRoot);

    initParameters();

    modelFile = fullfile(projectRoot, 'models', 'VFD_SinglePhase.slx');
    builderFile = fullfile(projectRoot, 'scripts', 'buildVFDModel.m');
    needsBuild = rebuildModel || ~exist(modelFile, 'file');
    if ~needsBuild && exist(builderFile, 'file')
        needsBuild = dir(builderFile).datenum > dir(modelFile).datenum;
    end
    if needsBuild
        fprintf('Building Simulink model...\n');
        buildVFDModel();
    else
        fprintf('Model OK: %s\n', modelFile);
    end

    load_system(modelFile);
    fprintf('Ready. Run:  runSimulation(50);\n');
end
