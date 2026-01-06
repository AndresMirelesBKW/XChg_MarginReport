function [imBalances,logfile] = XMRInitialMarginBalances(valDate,startDate,config,logfile)
%% XMRInitialMarginBalances loads the SocGen BKW_Balances CSV, calculates the EEC and formats the IM for the DB
%
% [imBalances,logfile] = XMRInitialMarginBalances(valDate,startDate,config,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   config (struct): configfile
%   conn (connection): DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   imBalances (cell): ICE initial margin table
%   - imBalances(:,1): valuation date
%   - imBalances(:,2): valuation date
%   - imBalances(:,3): currency
%   - imBalances(:,4): exchange
%   - imBalances(:,5): commodity - 'ALL'
%   - imBalances(:,6:7): place holder
%   - imBalances(:,8): ImFinal
%   logfile (FileLogger): logfile
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    imBalances = []; % initialise

    %% Determine report file from archive & extract basic columns
    configSG = config.report;
    configIM = config.initial_margin;
    
    fileArchive = UtilFilesOnArchive(configSG.path,startDate,now); %search BKW_Balances files on the the SocGenArchive
    fileStr = [configIM.balance,datestr(valDate,'yyyymmdd'),'.csv']; %fileStr to keep
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,fileStr)) 
            fileArchive(i,:)=[];            
        end    
    end  

    if isempty(fileArchive) %there is no new SocGen file
        noReport = fileStr;
        logfile = logfile.err('No report: %s',fileStr);  
        
    else  %there is a new SocGen file
        noReport = [];
        IM.report = readtable(fullfile(fileArchive(1).folder,fileArchive(1).name)); %IM report  
        logfile = logfile.msg('Load report: %s / #rows: %d',fileStr,size(IM.report,1));            
    end
    
    %% remove lines without IM
    IM.report(IM.report.Initial_Amount==0,:) = [];
    
    %% format 'Account' to exchange
    IM.report.Account = cellfun(@(x) x(2:end-1), IM.report.Account, 'UniformOutput', false); % remove B and comoditiy identifier from account to only keep exchange
    for r = 1:numel(IM.report.Account)
        switch  IM.report.Account{r} 
            case 'MAS'
                IM.report.Account(r) = {'All Exchanges'};
            case 'SPO'
                IM.report.Account(r) = {'Spot'};
            case 'NDX'
                IM.report.Account(r) = {'ICE'};
        end
    end
     
    %% loop over currencies, format table and calculate difference between IM and provided balances to extract the ECC 
    curr = unique(IM.report.Currency); % unique currencies
    exch = unique(IM.report.Account); % unique exchanges
    EoD = datestr(valDate, 'yyyy-mm-dd'); % validation date
    for c = 1:numel(curr) 
        indCurMaster = strcmpi(IM.report.Currency, curr(c)) & contains(IM.report.Account,'All Exchanges') ; % index of IM for master account
        indCurSPOT = strcmpi(IM.report.Currency, curr(c)) & contains(IM.report.Account,'Spot'); % index of IM for spot account
        indCur = strcmpi(IM.report.Currency, curr(c)) & ~indCurMaster & ~indCurSPOT; % index of IM for spot account
        for e  =1:numel(exch)
            indCurExch = strcmpi(IM.report.Currency, curr(c)) & contains(IM.report.Account,exch(e)); % index of IM for exchange
            if any(indCurExch) && any(indCurExch ~= indCurMaster) && any(indCurExch ~= indCurSPOT)
                ExchSum = sum(IM.report.Initial_Amount(indCurExch)); % IM sum of subaccounts for each exchange
                % format output
                imBalances = [imBalances;[{EoD}, {EoD}, curr(c), exch(e), exch(e), {''}, {''}, num2cell(ExchSum)]];

                logfile = logfile.succ('Total IM for %s: %f %s', exch{e}, ExchSum, curr{c});   
            end
        end
        
        % IM from Master account
        TotIM = IM.report.Initial_Amount(indCurMaster);
%         imBalances = [imBalances;[{EoD}, {EoD}, curr(c), {'All Exchanges'}, {'All Exchanges'}, {''}, {''}, num2cell(TotIM)]];
        logfile = logfile.succ('Total IM in %s: %f', curr{c}, TotIM);
        
        % spot IM
        SpotIM = IM.report.Initial_Amount(indCurSPOT);
        if ~isempty(SpotIM)
%             imBalances = [imBalances;[{EoD}, {EoD}, curr(c), {'Spot'}, {'Spot'}, {''}, {''}, num2cell(SpotIM)]]; 
            logfile = logfile.succ('Total spot IM in %s: %f %s', curr{c}, SpotIM);
        end

        % ECC charge as 'Other': TotIM - ExchIM for each currency
        ECC = TotIM - sum(IM.report.Initial_Amount(indCur));
        if ~isempty(ECC)
            imBalances = [imBalances;[{EoD}, {EoD}, curr(c), {'Other'}, {'Other'}, {''}, {''}, num2cell(ECC)]];
            logfile = logfile.succ('Total other IM in %s: %f %s', curr{c}, ECC);
        end

    end
end