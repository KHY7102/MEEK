function simOut = runVFD(fOutHz)
%RUNVFD One-click entry point for the single-phase VFD simulation.
%
%   simOut = runVFD()       % build (if needed), simulate at 50 Hz
%   simOut = runVFD(25)     % simulate at 25 Hz output

    if nargin < 1
        fOutHz = [];
    end

    projectRoot = fileparts(mfilename('fullpath'));
    cd(projectRoot);
    setupProject(true);

    if isempty(fOutHz)
        simOut = runSimulation();
    else
        simOut = runSimulation(fOutHz);
    end
end
