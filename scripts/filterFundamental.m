function yFund = filterFundamental(t, y, fOut)
%FILTERFUNDAMENTAL Extract the fundamental component from a PWM voltage trace.
%   yFund = filterFundamental(t, y, fOut) applies a zero-phase low-pass
%   filter with cutoff ~1.5*fOut to recover the smooth sine inside SPWM.
%   Returns empty if the segment is too short or sampling is inadequate.

    yFund = [];

    if isempty(t) || isempty(y) || numel(t) < 10
        return;
    end

    t = t(:);
    y = y(:);
    n = numel(t);
    if n ~= numel(y)
        n = min(n, numel(y));
        t = t(1:n);
        y = y(1:n);
    end

    duration = t(end) - t(1);
    if duration <= 0 || fOut <= 0
        return;
    end

  % Need at least ~3 output cycles for a meaningful fundamental estimate.
    if duration < 3 / fOut
        return;
    end

    dt = diff(t);
    if any(dt <= 0)
        return;
    end

    fs = 1 / mean(dt);
    fc = 1.5 * fOut;
    if fc >= 0.45 * fs
        return;
    end

    [b, a] = butter(4, fc / (fs / 2), 'low');
    minLen = 3 * (max(numel(a), numel(b)) - 1);
    if n <= minLen
        return;
    end

    yFund = filtfilt(b, a, y);
end
