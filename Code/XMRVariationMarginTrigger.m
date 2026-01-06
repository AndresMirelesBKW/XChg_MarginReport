function [vmTrigger,logfile] = XMRVariationMarginTrigger(vmFinal,valDate,margin,fx,config,logfile)
%% XMRComputeVariationMarginTable computes the trigger variation margin tables
%
% [vmTrigger,logfile] = XMRVariationMarginTrigger(vmFinal,valDate,margin,config,logfile)
%
% INPUT:
%   vmFinal (cell): variation margin table (final)
%   valDate (double): valuation date (EoD date)
%   margin (cell): margin details
%   fx (struct): spot FX rates (1CHF = x CCY)
%   config (struct): configfile
%   logfile (FileLogger): logfile
%OUTPUT:
%   vmTrigger (cell): variation margin table (trigger)
%   logfile (FileLogger): logfile
    
    if isempty(vmFinal)
        ME = MException('XMRVariationMarginTrigger:MissingData','Required data missing.');
        throw(ME);
    end

    configSG = config.report;
    configTM = config.trigger_margin;

    formatVaR = configTM.var.source.file(end-11:end-4);
    backDays = 0;
    while ~exist('configP','var')
        try
            fileVaR = strrep(configTM.var.source.file,formatVaR,datestr(valDate-backDays,formatVaR));
            load(fileVaR);
            logfile = logfile.succ('Load VaR-File %s',fileVaR);
            pfs = fieldnames(configP.allegro); %portfolios in VaR file
        catch
            logfile = logfile.err('VaR-File %s does not exist',fileVaR); 
            backDays = backDays+1;
        end
    end    
               
    vmTrigger = vmFinal; %initialization
    vmTrigger(:,2) = strcat(vmTrigger(:,2),configTM.limit_code);
    vmTrigger(:,3) = strcat(vmTrigger(:,3),configTM.limit_name);
 
    for i=1:numel(configTM.var.portfolio)
        indexCurPF = ismember(pfs,configTM.var.portfolio{i}.id);
        
        ccy = configP.allegro.(pfs{indexCurPF}).currency;        
        indexCurVM = ismember(vmTrigger(:,5),ccy);  
        vmTrigger{indexCurVM,6} = vmTrigger{indexCurVM,6} - fx.(ccy)*CVaR95(indexCurPF,2); %1-Week 95%-CVaR (in CHF) times spot FX 
        
        indexVMPrev = ismember(margin(:,2),vmTrigger{indexCurVM,2});
        vmTrigger{indexCurVM,7} = vmTrigger{indexCurVM,6} - margin{indexVMPrev,3};
        logfile = logfile.succ('CVaR95: %d | %s | %s | %d ',fx.(ccy)*CVaR95(indexCurPF,2),vmTrigger{i,[2,3,6]});    
    end    

end