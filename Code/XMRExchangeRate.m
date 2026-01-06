function [fx,logfile] = XMRExchangeRate(valDate,config,server,logfile)
%% XMRExchangeRate determines the spot exchange rates to compute the CVaR in 
%% the portfolio currency
%
% [fx,logfile] = XMRExchangeRate(config,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   config (struct): configfile
%   server (cell):
%   - server(1) (str): ServerName
%   - server(2) (str): UserName
%   - server(3) (str): PassWord
%   logfile (FileLogger): logfile
%OUTPUT:
%   fx (struct): spot FX rates (1CHF = x CCY)
%   logfile (FileLogger): logfile
    
    configSG = config.report;
    configTM = config.trigger_margin;

    [~,fxCHFEUR,downloadError] = EMX_TimeSeriesNumeric_Get(server,strrep(configTM.fx,'%cur%','CHF'),'DAILY','NONE',valDate-7,valDate);
    if isempty(downloadError{:})
        fxCHFEUR = fxCHFEUR(find(~isnan(fxCHFEUR),1,'last')); %find the last non-NaN value on/before valDate
    else
        ME = MException('XMRExchangeRate:DownloadFX','Download FX model: %s',downloadError{:});
        throw(ME);
    end        

    cur = strsplit(configSG.currency,';'); %currencies   
    for i=1:numel(cur)
        if strcmpi(cur(i),'EUR')
            fx.(cur{i}) = 1/fxCHFEUR;
        else
            [~,fxTmp,downloadError] = EMX_TimeSeriesNumeric_Get(server,strrep(configTM.fx,'%cur%',cur(i)),'DAILY','NONE',valDate-7,valDate);
            if isempty(downloadError{:})
                fxTmp = fxTmp(find(~isnan(fxTmp),1,'last')); 
                fx.(cur{i}) = fxTmp/fxCHFEUR;
            else
                ME = MException('XMRExchangeRate:DownloadFX','Download FX model: %s',downloadError{:});
                throw(ME);
            end             
        end
        logfile = logfile.msg('Spot FX CHF-%s: %0.4f',cur{i},fx.(cur{i}));    
    end
end