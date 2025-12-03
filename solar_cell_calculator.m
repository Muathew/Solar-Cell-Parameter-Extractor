
%% Solar Cell Parameter Extractor
% Calculates parameters of a solar cell given a dataset.
% Exports formatted CSV and PNGs.

clear; clc; close all;

%% configuration, filename can be changed
filename = 'solar_cell_data.xlsx';      
CellArea_cm2 = 1.0;                     

% --- BASELINE DEFINITION (STRICT) ---
Target_Sheet_Name = 'baseline_10cm_20C_temp'; 
Ref_Temp_C = 20;                              
Ref_Dist_cm = 10;                             

% Light Source Spec
Base_PowerDensity_kWm2 = 0.35;          
Base_Distance_cm = 10;                  

% Physical Constants
TRef_Kelvin_Offset = 273.15; 

% Styling
Font_Name = 'Times New Roman'; 
Font_Size = 12;                
Line_Width = 1.5;

%% Initilization
sheetList = sheetnames(filename);

varNames = {'RunName', 'Temp_C', 'Dist_cm', 'Irradiance_W_m2', ...
            'Voc_V', 'Isc_A', 'Vmp_V', 'Imp_A', 'Pmax_W', ...
            'FF_Pct', 'Efficiency_Pct', ...
            'Rs_Ohm', 'Rsh_Ohm', 'n_Ideal', 'I0_A', 'IL_A', 'RMSE'};
        
varTypes = {'string', 'double', 'double', 'double', ...
            'double', 'double', 'double', 'double', 'double', ...
            'double', 'double', ...
            'double', 'double', 'double', 'double', 'double', 'double'};

resultsTable = table('Size', [length(sheetList), length(varNames)], ...
    'VariableTypes', varTypes, 'VariableNames', varNames);

% --- FIGURE SETUP ---
fig_props = {'Color', 'w', 'InvertHardcopy', 'off'};

% Figure 1: Baseline Analysis
f1 = figure(1); set(gcf, 'Position', [100, 100, 1000, 450], fig_props{:});
t1 = tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(t1, sprintf('Baseline Characteristics (%d^{\\circ}C, %d cm)', Ref_Temp_C, Ref_Dist_cm), ...
    'FontName', Font_Name, 'FontSize', 14, 'Color', 'k');
ax1_iv = nexttile(t1); hold on; 
ax1_pv = nexttile(t1); hold on;

% Figure 2: Distance Comparison
f2 = figure(2); set(gcf, 'Position', [150, 150, 1000, 450], fig_props{:});
t2 = tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(t2, 'Effect of Distance vs Baseline', 'FontName', Font_Name, 'FontSize', 14, 'Color', 'k');
ax2_iv = nexttile(t2); hold on; 
ax2_pv = nexttile(t2); hold on;

% Figure 3: Temperature Comparison
f3 = figure(3); set(gcf, 'Position', [200, 200, 1000, 450], fig_props{:});
t3 = tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(t3, 'Effect of Temperature vs Baseline', 'FontName', Font_Name, 'FontSize', 14, 'Color', 'k');
ax3_iv = nexttile(t3); hold on; 
ax3_pv = nexttile(t3); hold on;

% Figure 4: Intensity Analysis (Split View)
f4 = figure(4); set(gcf, 'Position', [250, 250, 1000, 450], fig_props{:});
t4 = tiledlayout(1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(t4, 'Intensity Analysis: ln(I_{sc}) vs V_{oc}', 'FontName', Font_Name, 'FontSize', 14, 'Color', 'k');

% Left Plot: Raw Data
ax4_raw = nexttile(t4); hold on; 
title(ax4_raw, 'Raw Data Points', 'Color', 'k');

% Right Plot: Linear Fit
ax4_fit = nexttile(t4); hold on; 
title(ax4_fit, 'Linear Fit & Extraction', 'Color', 'k');

colors = lines(length(sheetList)); 

% Storage for fitting
fit_voc = [];
fit_ln_isc = [];

%% Baseline detection
baseIdx = find(strcmpi(sheetList, Target_Sheet_Name), 1);
if isempty(baseIdx)
    warning('Exact sheet "%s" not found. Searching for generic "baseline"...', Target_Sheet_Name);
    baseIdx = find(contains(sheetList, 'baseline', 'IgnoreCase', true), 1);
end
if isempty(baseIdx), error('CRITICAL: No baseline sheet found.'); end
baseName = sheetList(baseIdx);

fprintf('Processing... (Baseline: %s)\n', baseName);

%% Main loop
for i = 1:length(sheetList)
    currentSheet = sheetList(i);
    
    % Import & Clean
    raw_data = readtable(filename, 'Sheet', currentSheet);
    data = rmmissing(raw_data);
    V = data.Voltage; I = data.Current;
    valid = isfinite(V) & isfinite(I) & V>=0 & I>=-0.01; 
    V = V(valid); I = I(valid);
    if isempty(V), continue; end
    
    % Parse Conditions
    T_C = Ref_Temp_C; Dist = Ref_Dist_cm;
    tMatch = regexp(currentSheet, '(\d+)C', 'tokens');
    if ~isempty(tMatch), T_C = str2double(tMatch{1}{1}); end
    dMatch = regexp(currentSheet, '(\d+)cm', 'tokens');
    if ~isempty(dMatch), Dist = str2double(dMatch{1}{1}); end
    T_K = T_C + TRef_Kelvin_Offset;
    
    % Physics
    Base_Irr_W_m2 = Base_PowerDensity_kWm2 * 1000;
    if Dist > 0, Current_Irr_W_m2 = Base_Irr_W_m2 * (Base_Distance_cm / Dist)^2;
    else, Current_Irr_W_m2 = Base_Irr_W_m2; end
    Pin_Watts = Current_Irr_W_m2 * (CellArea_cm2 / 10000);
    
    % Basic Params
    [Pmax, idx_pmax] = max(V .* I);
    V_mp = V(idx_pmax); I_mp = I(idx_pmax);
    Isc = max(I); Voc = max(V);
    if (Voc*Isc)>0, FF=(Pmax/(Voc*Isc))*100; else, FF=0; end
    if Pin_Watts>0, Eff=(Pmax/Pin_Watts)*100; else, Eff=0; end
    
    try
        % Fitting
        [p, rmse] = fitSolarEquation(V, I, T_K);
        I_L_fit = p(1); I_0_fit = p(2); n_fit = p(3); Rs_fit = p(4); Rsh_fit = p(5);

        % Smooth Curve
        V_smooth = linspace(0, Voc*1.1, 200); 
        I_smooth = solveCurrentLambertW(V_smooth, p, T_K);
        limit_mask = I_smooth >= -0.15 * Isc; 
        V_smooth = V_smooth(limit_mask);
        I_smooth = I_smooth(limit_mask);
        P_smooth = V_smooth .* I_smooth;
        
        % Populate Table
        resultsTable.RunName(i)      = currentSheet;
        resultsTable.Temp_C(i)       = T_C;
        resultsTable.Dist_cm(i)      = Dist;
        resultsTable.Irradiance_W_m2(i) = round(Current_Irr_W_m2, 2);
        resultsTable.Voc_V(i)        = Voc;
        resultsTable.Isc_A(i)        = Isc;
        resultsTable.Vmp_V(i)        = V_mp;
        resultsTable.Imp_A(i)        = I_mp;
        resultsTable.Pmax_W(i)       = Pmax;
        resultsTable.FF_Pct(i)       = FF;
        resultsTable.Efficiency_Pct(i)= Eff;
        resultsTable.Rs_Ohm(i)       = Rs_fit;
        resultsTable.Rsh_Ohm(i)      = Rsh_fit;
        resultsTable.n_Ideal(i)      = n_fit;    
        resultsTable.I0_A(i)         = I_0_fit;  
        resultsTable.IL_A(i)         = I_L_fit;  
        resultsTable.RMSE(i)         = rmse;
        
        % Plotting logic 
        
        % Legend Label
        if i == baseIdx
            lbl = sprintf('Baseline');
            col = 'k'; lw = 2; marker = 'o';
        elseif contains(currentSheet, 'cm', 'IgnoreCase', true)
            lbl = sprintf('%d cm', Dist);
            col = colors(i,:); lw = Line_Width; marker = 's';
        else
            lbl = sprintf('%d ^{\\circ}C', T_C);
            col = colors(i,:); lw = Line_Width; marker = '^';
        end

        % FIGURE 4: ln(Isc) vs Voc (FILTER: INTENSITY/DISTANCE ONLY)
        isIntensityRun = (i == baseIdx) || contains(currentSheet, 'cm', 'IgnoreCase', true);
        
        if isIntensityRun && Isc > 0
            ln_Isc = log(Isc);
            % Plot 1: Raw
            plot(ax4_raw, Voc, ln_Isc, marker, 'Color', col, 'MarkerFaceColor', col, ...
                 'MarkerSize', 8, 'DisplayName', lbl);
             
            % Plot 2: Fit (Points Only)
            plot(ax4_fit, Voc, ln_Isc, marker, 'Color', col, 'MarkerFaceColor', col, ...
                 'MarkerSize', 8, 'HandleVisibility', 'off'); % Hide from legend to avoid duplicates
            
            % Collect Data
            fit_voc(end+1) = Voc;
            fit_ln_isc(end+1) = ln_Isc;
        end

        % FIGURE 1: Baseline
        if i == baseIdx
            plot(ax1_iv, V, I, 'o', 'MarkerEdgeColor', 'none', 'MarkerFaceColor', [0.6 0.6 0.6], 'MarkerSize', 4, 'DisplayName', 'Raw Data');
            plot(ax1_iv, V_smooth, I_smooth, 'k-', 'LineWidth', 2, 'DisplayName', 'Model Fit');
            
            plot(ax1_pv, V, V.*I, 'o', 'MarkerEdgeColor', 'none', 'MarkerFaceColor', [0.6 0.6 0.6], 'MarkerSize', 4, 'DisplayName', 'Raw Data');
            plot(ax1_pv, V_smooth, P_smooth, 'k-', 'LineWidth', 2, 'DisplayName', 'Model Fit');
            
            hold(ax1_pv, 'on');
            plot(ax1_pv, V_mp, Pmax, 'rp', 'MarkerSize', 10, 'MarkerFaceColor', 'r', 'DisplayName', 'MPP');
            yline(ax1_pv, Pmax, 'r:', 'LineWidth', 1, 'HandleVisibility', 'off');
            xline(ax1_pv, V_mp, 'r:', 'LineWidth', 1, 'HandleVisibility', 'off');
            text(ax1_pv, V_mp*0.95, Pmax*0.9, sprintf('P_{max} = %.3f W', Pmax), 'Color', 'r', 'FontName', Font_Name);
            
            plot(ax1_iv, Voc, 0, 'bs', 'MarkerFaceColor', 'b', 'MarkerSize', 6, 'DisplayName', 'V_{oc}');
            plot(ax1_iv, 0, Isc, 'g^', 'MarkerFaceColor', 'g', 'MarkerSize', 6, 'DisplayName', 'I_{sc}');
            
            % Baseline Refs for other figs
            ref_lbl = 'Baseline';
            plot(ax2_iv, V_smooth, I_smooth, 'k--', 'LineWidth', 1.5, 'DisplayName', ref_lbl);
            plot(ax2_pv, V_smooth, P_smooth, 'k--', 'LineWidth', 1.5, 'DisplayName', ref_lbl);
            plot(ax3_iv, V_smooth, I_smooth, 'k--', 'LineWidth', 1.5, 'DisplayName', ref_lbl);
            plot(ax3_pv, V_smooth, P_smooth, 'k--', 'LineWidth', 1.5, 'DisplayName', ref_lbl);
            continue;
        end
        
        % FIGURE 2: distance/light intensity variation
        if contains(currentSheet, 'cm', 'IgnoreCase', true)
            plot(ax2_iv, V_smooth, I_smooth, 'Color', col, 'LineWidth', lw, 'DisplayName', lbl);
            plot(ax2_pv, V_smooth, P_smooth, 'Color', col, 'LineWidth', lw, 'DisplayName', lbl);
        end
        
        % FIGURE 3: Temperature variation
        if contains(currentSheet, 'Temp', 'IgnoreCase', true) || ...
           (contains(currentSheet, 'C', 'IgnoreCase', true) && ~contains(currentSheet, 'cm')) || ...
           (contains(currentSheet, 'C', 'IgnoreCase', true) && Dist == Ref_Dist_cm)
            plot(ax3_iv, V_smooth, I_smooth, 'Color', col, 'LineWidth', lw, 'DisplayName', lbl);
            plot(ax3_pv, V_smooth, P_smooth, 'Color', col, 'LineWidth', lw, 'DisplayName', lbl);
        end
        
    catch
        warning(['Failed on ' currentSheet]);
    end
end

%%POST-PROCESSING: FIGURE 4 FITTING
% Fit Line: ln(Isc) = (q/nkT)*Voc + const
if length(fit_voc) > 1
    [fit_voc_sort, sIdx] = sort(fit_voc);
    fit_ln_isc_sort = fit_ln_isc(sIdx);
    
    % Linear Regression
    p = polyfit(fit_voc_sort, fit_ln_isc_sort, 1);
    y_fit = polyval(p, fit_voc_sort);
    
    % Plot Line on Right Panel (ax4_fit)
    plot(ax4_fit, fit_voc_sort, y_fit, 'r-', 'LineWidth', 2, 'DisplayName', 'Linear Fit');
    
    % Calculate n (Ideality Factor)
    slope = p(1);
    q_const = 1.602e-19; k_const = 1.38e-23; T_ref = Ref_Temp_C + 273.15; 
    n_extracted = q_const / (slope * k_const * T_ref);
    
    % R-Squared
    yresid = fit_ln_isc_sort - y_fit;
    SSresid = sum(yresid.^2);
    SStotal = (length(fit_ln_isc_sort)-1) * var(fit_ln_isc_sort);
    rsq = 1 - SSresid/SStotal;
    
    % Annotation
    str = sprintf('Slope = %.2f\nn = %.2f\nR^2 = %.3f', slope, n_extracted, rsq);
    
    % Place text on graph
    xlims = xlim(ax4_fit); ylims = ylim(ax4_fit);
    text(ax4_fit, xlims(1) + 0.05*(xlims(2)-xlims(1)), ylims(2) - 0.1*(ylims(2)-ylims(1)), ...
        str, 'VerticalAlignment','top', 'Color', 'r', 'FontName', Font_Name, ...
        'EdgeColor', 'k', 'BackgroundColor', 'w');
end

% Style Figure 4 Axes
xlabel(ax4_raw, 'Open Circuit Voltage (V)', 'Color', 'k'); ylabel(ax4_raw, 'ln(I_{sc})', 'Color', 'k');
xlabel(ax4_fit, 'Open Circuit Voltage (V)', 'Color', 'k'); ylabel(ax4_fit, 'ln(I_{sc})', 'Color', 'k');

%% Formatting
resultsTable = resultsTable(~ismissing(resultsTable.RunName), :);

iv_axes = [ax1_iv, ax2_iv, ax3_iv];
pv_axes = [ax1_pv, ax2_pv, ax3_pv];
all_axes = [iv_axes, pv_axes, ax4_raw, ax4_fit]; 

for ax = all_axes
    grid(ax, 'on');
    set(ax, 'Color', 'w', 'XColor', 'k', 'YColor', 'k', 'GridColor', 'k', 'GridAlpha', 0.15);
    ax.FontSize = Font_Size;
    ax.FontName = Font_Name;
    ax.LineWidth = 1;
    ax.Box = 'on';
    
    % General Axis clamping (Skip Fig 4 scatter)
    if ~ismember(ax, [ax4_raw, ax4_fit])
        xlabel(ax, 'Voltage (V)', 'Color', 'k');
        lines_in_ax = findobj(ax, 'Type', 'line');
        if ~isempty(lines_in_ax)
            all_x = [lines_in_ax.XData]; all_y = [lines_in_ax.YData];
            xlim(ax, [0, max(all_x)]);
            maxY = max(all_y); minY = min(all_y);
            if minY < -0.15 * maxY, minY = -0.15 * maxY; end
            ylim(ax, [minY, maxY * 1.1]);
        end
    end
end

% Specific Labels
for ax = iv_axes
    ylabel(ax, 'Current (A)', 'Color', 'k', 'FontWeight', 'bold');
    title(ax, 'Current-Voltage (IV) Curve', 'Color', 'k');
end
for ax = pv_axes
    ylabel(ax, 'Power (W)', 'Color', 'k', 'FontWeight', 'bold');
    title(ax, 'Power-Voltage (PV) Curve', 'Color', 'k');
end

% Legends
l1 = legend(ax1_iv, 'Location', 'southwest'); set(l1, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', 'k');
l2 = legend(ax1_pv, 'Location', 'northwest'); set(l2, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', 'k');
l3 = legend(ax2_iv, 'Location', 'best');      set(l3, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', 'k');
l4 = legend(ax3_iv, 'Location', 'best');      set(l4, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', 'k');
l5 = legend(ax4_raw, 'Location', 'best');     set(l5, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', 'k');
l6 = legend(ax4_fit, 'Location', 'best');     set(l6, 'Color', 'w', 'TextColor', 'k', 'EdgeColor', 'k');

%% Export Plots
disp('Exporting figures...');
exportgraphics(f1, 'LabReport_Baseline.png', 'Resolution', 300, 'BackgroundColor', 'w');
exportgraphics(f2, 'LabReport_Distance.png', 'Resolution', 300, 'BackgroundColor', 'w');
exportgraphics(f3, 'LabReport_Temperature.png', 'Resolution', 300, 'BackgroundColor', 'w');
exportgraphics(f4, 'LabReport_LnIsc_Voc.png', 'Resolution', 300, 'BackgroundColor', 'w');

%% Display Results
disp(' ');
disp('================================ FULL RESULTS TABLE ================================');
disp(resultsTable);
disp('====================================================================================');

%% Export Table (in engineering notation)
exportTable = resultsTable;
varsToFormat = {'Irradiance_W_m2', 'Voc_V', 'Isc_A', 'Vmp_V', 'Imp_A', 'Pmax_W', ...
                'FF_Pct', 'Efficiency_Pct', 'Rs_Ohm', 'Rsh_Ohm', ...
                'n_Ideal', 'I0_A', 'IL_A', 'RMSE'};

for i = 1:length(varsToFormat)
    vName = varsToFormat{i};
    if ismember(vName, exportTable.Properties.VariableNames)
        exportTable.(vName) = compose('%.3e', exportTable.(vName));
    end
end

writetable(exportTable, 'Solar_Analysis_Results.csv');
fprintf('Table exported to "Solar_Analysis_Results.csv".\n');
disp('Analysis Complete.');

%% Local functions
function [params, resnorm] = fitSolarEquation(V, I, T)
    q = 1.60217663e-19; k = 1.380649e-23;
    x0 = [max(I), 1e-9, 1.5, 0.1, 1000]; 
    lb = [0, 1e-13, 1.0, 0, 10]; ub = [inf, 1e-3, 4.0, 100, 1e6]; 
    options = optimoptions('lsqnonlin', 'Display', 'off');
    [params, resnorm] = lsqnonlin(@(x) objectiveInternal(x, V, I, T, q, k), x0, lb, ub, options);
end

function err = objectiveInternal(x, V, I, T, q, k)
    I_L=x(1); I_0=x(2); n=x(3); Rs=x(4); Rsh=x(5);
    Vt = (n * k * T) / q;
    arg = (V + I .* Rs) ./ Vt; arg(arg > 100) = 100;
    err = I_L - I_0 .* (exp(arg) - 1) - (V + I .* Rs) ./ Rsh - I;
end

function I_calc = solveCurrentLambertW(V, p, T)
    q=1.60217663e-19; k=1.380649e-23;
    IL=p(1); I0=p(2); n=p(3); Rs=p(4); Rsh=p(5);
    VT = (n*k*T)/q; 
    term1 = (Rsh*(IL+I0) - V) / (Rs+Rsh);
    term2 = (Rsh*I0*Rs) / (VT*(Rs+Rsh));
    exp_arg = (Rsh*(Rs*(IL+I0)+V)) / (VT*(Rs+Rsh)); exp_arg(exp_arg>100)=100;
    I_calc = term1 - (VT/Rs) * real(lambertw(term2 .* exp(exp_arg)));
end