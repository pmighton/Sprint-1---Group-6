%% Bridge SHM - Top 2 Frequency Peaks (Test 1, Sensor A15)
% Keeps the SAME plotting style/structure as the original script.
% Exports ONLY the frequencies (Hz) of the first two dominant FFT peaks.

%% 1. Setup Parameters
filePath = 'C:\Users\bvive\OneDrive\Desktop\4th Year\Ai Course\Rt345Bridge (3).h5';

% Only one sensor (per requirement)
sensors = {'A15'};

% Only Test 1 (per requirement)
testNums = {'1'};

% Only baseline_1 + 6 cases (no baseline_2)
cases = {'baseline_1', 'damage_1', 'damage_2', 'damage_3', 'damage_4', 'damage_5', 'damage_6'};

Fs = 128;                  % Sampling frequency
freqXLim = [0, 15];        % FFT plot x-limits
fMinHz = 0.5;              % Ignore DC/very-low-frequency drift
minDistHz = 1.5;           % Minimum separation between Peak 1 and Peak 2 (Hz)

allResults = table();

%% 2. Global Max Search (Pass 1) - for uniform y-limits
fprintf('Scanning all files for global maximums...\n');
globalMaxTime = 0;
globalMaxFreq = 0;

for c = 1:length(cases)
    for tNumIdx = 1:length(testNums)
        for s = 1:length(sensors)
            dataLoc = sprintf('/%s/acceleration/test_%s/%s/z', cases{c}, testNums{tNumIdx}, sensors{s});
            try
                tempData = h5read(filePath, dataLoc);
                tempData = tempData - mean(tempData);
                L = length(tempData);

                % Time Max
                currMaxTime = max(abs(tempData));
                if currMaxTime > globalMaxTime, globalMaxTime = currMaxTime; end

                % Freq Max
                Y = fft(tempData);
                P2 = abs(Y/L);
                P1 = P2(1:floor(L/2)+1);
                P1(2:end-1) = 2*P1(2:end-1);
                freq = Fs*(0:(L/2))/L;

                idxRange = (freq >= fMinHz) & (freq <= freqXLim(2));
                currMaxFreq = max(P1(idxRange));
                if currMaxFreq > globalMaxFreq, globalMaxFreq = currMaxFreq; end
            catch
                % If a dataset path is missing, skip quietly (matches original behavior)
            end
        end
    end
end

uniformTimeYLim = [-globalMaxTime * 1.1, globalMaxTime * 1.1];
uniformFreqYLim = [0, globalMaxFreq * 1.1];

%% 3. Process and Plot (Pass 2)
for c = 1:length(cases)
    currentCase = cases{c};

    for tNumIdx = 1:length(testNums)
        currentTest = testNums{tNumIdx};

        for figPage = 1:2
            startIdx = (figPage-1)*5 + 1;
            if startIdx > length(sensors)
                continue; % keep the original page loop but avoid empty figures
            end
            endIdx = min(figPage*5, length(sensors));
            sensorsToPlot = sensors(startIdx:endIdx);

            figTitle = sprintf('%s - Test %s - Group %d', currentCase, currentTest, figPage);
            figure('Name', figTitle, 'Color', 'w', 'Units', 'normalized', 'Position', [0.1, 0.05, 0.5, 0.85]);

            for s = 1:length(sensorsToPlot)
                sensorName = sensorsToPlot{s};
                dataLoc = sprintf('/%s/acceleration/test_%s/%s/z', currentCase, currentTest, sensorName);

                try
                    accelData = h5read(filePath, dataLoc);
                    accelData = accelData - mean(accelData);
                    L = length(accelData);
                    t = (0:L-1)/Fs;

                    % FFT
                    Y = fft(accelData);
                    P2 = abs(Y/L);
                    P1 = P2(1:floor(L/2)+1);
                    P1(2:end-1) = 2*P1(2:end-1);
                    freq = Fs*(0:(L/2))/L;

                    % Band for peak detection (ignore DC + limit to plot range)
                    idxBand = (freq >= fMinHz) & (freq <= freqXLim(2));
                    subFreq = freq(idxBand);
                    subP1 = P1(idxBand);

                    % Convert minDist from Hz to samples (based on FFT bin width)
                    binWidthHz = Fs / L;
                    minDistSamples = max(1, ceil(minDistHz / binWidthHz));

                    % --- Find peaks (robust: toolbox if available, otherwise fallback) ---
                    [pks, locs] = localFindPeaks(subP1, minDistSamples);

                    if isempty(pks)
                        p1_freq = NaN; p2_freq = NaN;
                        p1_amp  = NaN; p2_amp  = NaN;
                    else
                        % Sort peaks by magnitude (descending)
                        [sortedPks, idx] = sort(pks, 'descend');
                        p1_amp = sortedPks(1);
                        p1_freq = subFreq(locs(idx(1)));

                        if length(sortedPks) >= 2
                            p2_amp = sortedPks(2);
                            p2_freq = subFreq(locs(idx(2)));
                        else
                            p2_amp = NaN; p2_freq = NaN;
                        end
                    end

                    % --- Store ONLY frequencies (no amplitude columns in output) ---
                    caseNum = c; % 1=baseline_1, 2=damage_1, ...
                    newRow = table(caseNum, {currentCase}, {sensorName}, p1_freq, p2_freq, ...
                        'VariableNames', {'Case#', 'CaseLabel', 'Sensor', 'Peak1_Freq_Hz', 'Peak2_Freq_Hz'});
                    allResults = [allResults; newRow];

                    % Time Plot (UNCHANGED styling)
                    subplot(5, 2, 2*s-1);
                    plot(t, accelData, 'b'); ylim(uniformTimeYLim); grid on;
                    title(['Sensor ' sensorName ' (Time)']);

                    % Frequency Plot (UNCHANGED styling + peak markers)
                    subplot(5, 2, 2*s);
                    plot(freq, P1, 'r'); hold on;
                    if ~isnan(p1_freq)
                        plot(p1_freq, p1_amp, 'ko', 'MarkerFaceColor', 'k'); % Mark Peak 1
                    end
                    if ~isnan(p2_freq)
                        plot(p2_freq, p2_amp, 'ko', 'MarkerFaceColor', 'g'); % Mark Peak 2
                    end
                    xlim(freqXLim); ylim(uniformFreqYLim); grid on;
                    title(['Sensor ' sensorName ' (Freq)']);

                catch
                    % Skip missing path quietly (matches original behavior)
                end
            end
        end
    end
end

%% 4. Sort and Export (EXCEL)
allResults = sortrows(allResults, {'Case#'});

[outputDir, ~, ~] = fileparts(filePath);
outPath = fullfile(outputDir, 'Bridge_Top2_FrequencyPeaks_Test1_A15.xlsx');
writetable(allResults(:, {'Case#','Peak1_Freq_Hz','Peak2_Freq_Hz'}), outPath);

fprintf('Excel saved to: %s\n', outPath);

%% -------- Local Helper: Peak Finding with Fallback --------
function [pks, locs] = localFindPeaks(x, minDistSamples)
% Returns peak magnitudes (pks) and indices (locs) within x.
% Prefers findpeaks if available; otherwise uses a simple local-max fallback.

    if exist('findpeaks', 'file') == 2
        % Signal Processing Toolbox path
        [pks, locs] = findpeaks(x, 'MinPeakDistance', minDistSamples);
        return;
    end

    % --- Fallback local maxima detection ---
    x = x(:);
    n = length(x);
    if n < 3
        pks = []; locs = [];
        return;
    end

    % local maxima where x(i-1) < x(i) >= x(i+1)
    isPeak = false(n,1);
    for i = 2:n-1
        if x(i) > x(i-1) && x(i) >= x(i+1)
            isPeak(i) = true;
        end
    end

    locCandidates = find(isPeak);
    if isempty(locCandidates)
        pks = []; locs = [];
        return;
    end

    % Enforce minimum distance by greedy selection on descending height
    [~, order] = sort(x(locCandidates), 'descend');
    locCandidates = locCandidates(order);

    selected = [];
    for k = 1:length(locCandidates)
        loc = locCandidates(k);
        if isempty(selected) || all(abs(loc - selected) >= minDistSamples)
            selected(end+1,1) = loc; %#ok<AGROW>
        end
    end

    locs = sort(selected);
    pks = x(locs);
end
