function [imFinal,logfile] = XMRInitialMarginBasic(valDate,startDate,limits,margin,config,logfile)
%% XMRInitialMarginBasic computes the basic initial margin table (for Snowflake)
%
% [imFinal,logfile] = XMRInitialMarginBasic(valDate,startDate,config,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   startDate (double): 1-Jan in the year of valDate
%   limits (cell): corporate limits
%   margin (cell): margin details
%   config (struct): configfile
%   logfile (FileLogger): logfile
% OUTPUT:
%   imFinal (cell): initial margin table
%   - imFinal(:,1): valuation date
%   - imFinal(:,2): limit code (e.g., IM_EUR_CORPORATE)
%   - imFinal(:,3): limit name (e.g., Initial Margin Limit in EUR (Corporate))
%   - imFinal(:,4): limit category (LIQ)
%   - imFinal(:,5): limit unit (e.g., EUR)
%   - imFinal(:,6): current value
%   - imFinal(:,7): delta to the previous day
%   - imFinal(:,8): upper limit (from ALD)
%   - imFinal(:,9): lower limit (from ALD)
%   logfile (FileLogger): logfile

    configIM = config.initial_margin;
    configSG = config.report;
    
    cur = strsplit(configSG.currency,';'); %currencies
    accStruct = configIM.accounts; %account
    acc = fieldnames(accStruct); %account names
    imFinal = []; %initialization    

    %% Determine report file from archive & extract basic columns
    fileArchive = UtilFilesOnArchive(configSG.path,startDate,now); %search BKW_Balances files on the the SocGenArchive
    fileStr = [configIM.balance,datestr(valDate,'yyyymmdd'),'.csv']; %fileStr to keep
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,fileStr)) 
            fileArchive(i,:)=[];            
        end    
    end  
       
    if isempty(fileArchive) %there is no new SocGen file
        noReport = fileStr;
        logfile = logfile.err('No report: %s / use previous'' day values',fileStr);  
        
        %% Reproduce basic initial margin table from the day before
        for i=1:numel(acc)      
            for j=1:numel(cur)
                limit_type=fieldnames(accStruct.(acc{i}));
                for k=1:numel(limit_type)
                    limit_code = strrep(accStruct.(acc{i}).(limit_type{k}),'%cur%',cur{j});
                    indexLimit = ismember(limits(:,1),limit_code);                
                    indexMargin = ismember(margin(:,2),limit_code);
                    if any(indexMargin)&&~isempty(margin{indexMargin,3})   
                        value = margin{indexMargin,3};
                        delta = 0;
                        imFinal = [imFinal;{valDate,limits{indexLimit,1:2},configIM.limit_category,cur{j},value,delta,limits{indexLimit,3:4}}];
                        if strcmpi(limit_type{k},'corporate'); logfile = logfile.succ('%s | %s | %d',limit_code,limits{indexLimit,2},value); end
                    end
                end
            end
        end               
    else  %there is a new SocGen file
        noReport = [];
        IM.report = readtable(fullfile(fileArchive(1).folder,fileArchive(1).name)); %IM report  
        logfile = logfile.msg('Load report: %s / #rows: %d',fileStr,size(IM.report,1));            

        IM.date = IM.report.COB; %valuation date
        IM.cur = IM.report.Currency; %currency
        IM.acc = IM.report.Account; %account
        IM.value = IM.report.Initial_Amount; %initial margin 

        %% Generate basic initial margin table
        for i=1:numel(acc) %loop over accounts (BMAST,BSPOT)     
            for j=1:numel(cur) %loop over currencies (EUR,USD,GBP)                
                indexType = ismember(IM.acc,strsplit(accStruct.(acc{i}).accounts,';')) & ismember(IM.cur,cur{j});                            
                if any(indexType)
                    limit_type=fieldnames(accStruct.(acc{i}));
                    for k=1:numel(limit_type) %loop over limit types (CORPORATE,MH_INTERNAL)       
                        limit_code = strrep(accStruct.(acc{i}).(limit_type{k}),'%cur%',cur{j});
                        indexLimit = ismember(limits(:,1),limit_code);
                        indexMargin = ismember(margin(:,2),limit_code);
                        if any(indexLimit)
                            if ~any(indexMargin)||isempty(margin{indexMargin,3}) %if there is no/NaN value from the previous day: delta is the full value
                                delta = sum(IM.value(indexType));
                            else
                                delta = sum(IM.value(indexType)) - margin{indexMargin,3};
                            end
                
                            imFinal = [imFinal;{valDate,limits{indexLimit,1:2},configIM.limit_category,cur{j},sum(IM.value(indexType)),delta,limits{indexLimit,3:4}}];
                            if strcmpi(limit_type{k},'corporate'); logfile = logfile.succ('%s | %s | %d',limits{indexLimit,1:2},sum(IM.value(indexType))); end
                        end
                    end    
                end
            end
        end  
    end    
end