function [imOutput,logfile] = XMRInitialMarginSpot(valDate,reportDate,config,logfile)
%% XMRInitialMarginSpot computes the spot initial margin table (for csv)
%
% [imOutput,logfile] = XMRInitialMarginSpot(valDate,reportDate,config,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   reportDate (double): monitoring date 
%   config (struct): configfile
%   logfile (FileLogger): logfile
% OUTPUT:
%   imOutput (cell): initial margin table
%   - imOutput(:,1): valuation date
%   - imOutput(:,2): delivery month
%   - imOutput(:,3): currency 
%   - imOutput(:,4): exchange 
%   - imOutput(:,5): commodity
%   - imOutput(:,6): market
%   - imOutput(:,7): contract code
%   - imOutput(:,8): initial margin
%   logfile (FileLogger): logfile

    configIM = config.initial_margin;
    configSG = config.report;    
    cur = strsplit(configSG.currency,';'); %currencies

   %% Determine report file from archive & extract basic columns
    fileArchive = UtilFilesOnArchive(configSG.path,reportDate,today+1); %search BKW_Balances on the SocGenArchive
    fileStr = [configIM.balance,datestr(valDate,'yyyymmdd'),'.csv']; %fileStr to keep
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,fileStr)) || numel(fileArchive(i).name) ~= 25 %correct length of the file           
            fileArchive(i,:)=[];            
        end    
    end  
        
    if isempty(fileArchive)
        ME = MException('SGMInitialMarginSpot:NoReportFile','No report: %s',fileStr);
        throw(ME);
    else
        fileStr = fullfile(fileArchive(1).folder,fileArchive(i).name);        
        valDate = fileStr(end-11:end-4); %valuation date (i.e., the day with the EoD margin report)     
    end       
       
    IM.report = readtable(fileStr); %IM report  
    logfile = logfile.msg('Load report: %s / #rows: %d',fileStr,size(IM.report,1));            

    IM.date = IM.report.COB; %valuation date
    IM.cur = IM.report.Currency; %currency
    IM.acc = IM.report.Account; %account
    IM.value = IM.report.Initial_Amount; %initial margin 

    %% Generate the spot initial margin table  
    indS = 0;
    for i=1:numel(cur) %loop over currencies (EUR,USD,GBP)
        indexSpot = ismember(IM.acc,'BSPOT') & ismember(IM.cur,cur{i});
        if any(indexSpot)
            indS = indS + 1;
            VAL.date{indS,1} = datestr(IM.date(indexSpot));
            VAL.cur(indS,1) = IM.cur(indexSpot);
            VAL.exch{indS,1} = 'SPOT';
            VAL.comm{indS,1} = 'POWER';
            VAL.market{indS,1} = 'Spot';
            VAL.delmonth{indS,1} = datestr(dateshift(IM.date(1)+day(1),'start','month'));
            VAL.contr{indS,1} = 'SPOT';
            VAL.optType{indS,1} = '';
            VAL.strike{indS,1} = '';
            VAL.netqty{indS,1} = '';
            VAL.im(indS,1) = IM.value(indexSpot);     
        end
    end       
    imSpot = [VAL.date,VAL.cur,VAL.exch,VAL.comm,VAL.market,VAL.delmonth,VAL.contr,VAL.optType,VAL.strike,VAL.netqty,num2cell(VAL.im)];
    imSpot([imSpot{:,11}]'==0,:) = []; %remove lines for which IM is zero                 

    logfile = XMRWriteCSV(imSpot,valDate,[configSG.csv,configIM.csv_im_spot],{'ValuationDate','Currency','Exchange','Commodity','Market','DeliveryMonth','ContractCode','OptionType','OptionStrike','NetContracts','InitialMargin'},logfile);                              

    %% Output for DB
    imOutput = imSpot(:,[1,6,2,3,4,5,7,11]); 
end