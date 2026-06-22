function plotVFDResults(simOut, params)
%PLOTVFDRESULTS Plot all VFD voltages in one window (separate subplots).
%   Uses a short steady-state time window so waveforms are not compressed.
%   Inverter panel overlays the filtered fundamental; a second figure zooms
%   into the last few milliseconds to show individual PWM pulses.

    if nargin < 2 || isempty(params)
        if evalin('base', 'exist(''params'',''var'')')
            params = evalin('base', 'params');
        else
            params = initParameters();
        end
    end

    sigNames = {'V_input_AC','V_rectifier','V_dclink','V_inverter_AC'};
    titles = {
        'Input AC Voltage'
        'Rectifier Output Voltage'
        'DC Link Capacitor Voltage'
        'Inverter Output Voltage'
    };

    windowSec = params.plot.window_sec;
    fig = figure('Name', 'VFD Voltage Dashboard', 'NumberTitle', 'off', ...
        'Position', [80 120 1500 420]);
    tiledlayout(fig, 1, 4, 'Padding', 'compact', 'TileSpacing', 'compact');

    tEnd = NaN;
    for k = 1:numel(sigNames)
        [t, ~] = getVFDSignal(simOut, sigNames{k});
        if ~isempty(t)
            tEnd = max(tEnd, t(end));
        end
    end

    if isnan(tEnd)
        tEnd = params.solver.StopTime;
    end
    tStart = max(0, tEnd - windowSec);

    [invT, invY] = getVFDSignal(simOut, 'V_inverter_AC');
    fundCoeffs = fitFundamentalCoeffs(invT, invY, params.inverter.f_out, tStart, tEnd);

    for k = 1:numel(sigNames)
        ax = nexttile;
        [t, y] = getVFDSignal(simOut, sigNames{k});
        if isempty(t) || isempty(y)
            text(ax, 0.5, 0.5, 'No data', 'HorizontalAlignment', 'center');
            title(ax, titles{k});
            continue;
        end

        isInverter = strcmp(sigNames{k}, 'V_inverter_AC');
        if isInverter
            plotInverterTrace(ax, t, y, params, fundCoeffs);
        else
            plot(ax, t, y, 'LineWidth', 1);
        end

        xlim(ax, [tStart tEnd]);
        if any(strcmp(sigNames{k}, {'V_rectifier', 'V_dclink'}))
            ylim(ax, params.plot.ylim_dc);
        else
            ylim(ax, params.plot.ylim_ac);
        end
        grid(ax, 'on');
        title(ax, sprintf('%s (%.0f ms)', titles{k}, windowSec * 1e3));
        xlabel(ax, 'Time (s)');
        ylabel(ax, 'Voltage (V)');
    end

    sgtitle(fig, sprintf('VFD — Steady-State View (last %.0f ms)', windowSec * 1e3));

    plotInverterZoom(invT, invY, params, tEnd, fundCoeffs);
end

function plotInverterTrace(ax, t, y, params, fundCoeffs)
    plot(ax, t, y, 'LineWidth', 0.9);

    if ~params.plot.show_fundamental || ~fundCoeffs.ok
        return;
    end

    [tFund, yFund] = synthesizeFundamental(t, params.inverter.f_out, fundCoeffs, ...
        params.inverter.pwm_enable_time);
    if isempty(yFund)
        return;
    end

    hold(ax, 'on');
    plot(ax, tFund, yFund, 'Color', params.plot.fundamental_color, 'LineWidth', 2);
    hold(ax, 'off');
    legend(ax, {'PWM voltage', 'Fundamental (filtered)'}, 'Location', 'best');
end

function plotInverterZoom(t, y, params, tEnd, fundCoeffs)
    if isempty(t) || isempty(y)
        return;
    end

    zoomSec = params.plot.inverter_zoom_sec;
    tZoomStart = max(0, tEnd - zoomSec);
    idxPlot = t >= tZoomStart & t <= tEnd;

    fig = figure('Name', 'Inverter PWM Detail', 'NumberTitle', 'off', ...
        'Position', [120 80 800 400]);
    ax = axes(fig);
    plot(ax, t(idxPlot), y(idxPlot), 'LineWidth', 0.9);

    if params.plot.show_fundamental && fundCoeffs.ok
        [tFund, yFund] = synthesizeFundamental(t, params.inverter.f_out, fundCoeffs, tZoomStart);
        idxFund = tFund >= tZoomStart & tFund <= tEnd;
        if any(idxFund)
            hold(ax, 'on');
            plot(ax, tFund(idxFund), yFund(idxFund), ...
                'Color', params.plot.fundamental_color, 'LineWidth', 2);
            hold(ax, 'off');
            legend(ax, {'PWM voltage', 'Fundamental (filtered)'}, 'Location', 'best');
        end
    end

    xlim(ax, [tZoomStart tEnd]);
    ylim(ax, params.plot.ylim_ac);
    grid(ax, 'on');
    title(ax, sprintf('Inverter Output — PWM Detail (last %.0f ms)', zoomSec * 1e3));
    xlabel(ax, 'Time (s)');
    ylabel(ax, 'Voltage (V)');
end

function coeffs = fitFundamentalCoeffs(t, y, fOut, tStart, tEnd)
%FITFUNDAMENTALCOEFFS Least-squares sine/cosine fit on the steady-state window.
    coeffs = struct('a', 0, 'b', 0, 'ok', false);

    idx = t >= tStart & t <= tEnd;
    tp = t(idx);
    yp = y(idx);
    if numel(tp) < 10
        return;
    end

    duration = tp(end) - tp(1);
    if duration < 1.5 / fOut
        return;
    end

    omega = 2 * pi * fOut;
    basis = [sin(omega * tp), cos(omega * tp)];
    c = basis \ yp;
    coeffs.a = c(1);
    coeffs.b = c(2);
    coeffs.ok = true;
end

function [tOut, yOut] = synthesizeFundamental(t, fOut, coeffs, tMin)
%SYNTHESIZEFUNDAMENTAL Reconstruct fitted fundamental from tMin onward.
    tOut = [];
    yOut = [];

    idx = t >= tMin;
    if ~any(idx)
        return;
    end

    tOut = t(idx);
    omega = 2 * pi * fOut;
    yOut = coeffs.a * sin(omega * tOut) + coeffs.b * cos(omega * tOut);
end
