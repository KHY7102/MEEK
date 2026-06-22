function [t, y] = getVFDSignal(simOut, sigName)
%GETVFDSIGNAL Return time and data for a logged VFD measurement.

    t = [];
    y = [];

    if isfield(simOut, 'logsout') && ~isempty(simOut.logsout)
        try
            el = simOut.logsout.get(sigName);
            y = el.Values.Data;
            t = el.Values.Time;
            return;
        catch
        end
    end

    try
        ts = simOut.get(sigName);
        if isa(ts, 'timeseries')
            y = ts.Data;
            t = ts.Time;
        else
            y = ts(:);
            t = simOut.tout;
            if numel(t) ~= numel(y)
                n = min(numel(t), numel(y));
                y = y(1:n);
                t = t(1:n);
            end
        end
    catch
    end
end
