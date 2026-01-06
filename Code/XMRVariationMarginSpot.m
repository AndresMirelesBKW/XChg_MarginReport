function [vmOutput,logfile] = XMRVariationMarginSpot(valDate,reportDate,config,conn,logfile)
%% XMRVariationMarginSpot computes the spot variation margin table (for csv)
%
% [vmOutput,logfile] = XMRVariationMarginSpot(valDate,reportDate,config,conn,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   reportDate (double): monitoring date 
%   config (struct): configfile
%   conn (connection): DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   vmOutput (cell): variation margin table
%   - vmOutput(:,1): valuation date
%   - vmOutput(:,2): delivery month
%   - vmOutput(:,3): currency 
%   - vmOutput(:,4): exchange 
%   - vmOutput(:,5): commodity
%   - vmOutput(:,6): market
%   - vmOutput(:,7): contract code
%   - vmOutput(:,8): variation margin
%   logfile (FileLogger): logfile

    configVM = config.variation_margin;
    configSG = config.report;
   
    %% Determine report file from archive & extract basic columns
    fileArchive = UtilFilesOnArchive(configSG.path,reportDate,today+1); %search BKW_Spot on the SocGenArchive
    fileStr = [configVM.spot,datestr(valDate,'yyyymmdd'),'.csv']; %fileStr to keep
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,fileStr)) || numel(fileArchive(i).name) ~= 21 %correct length of the file           
            fileArchive(i,:)=[];            
        end    
    end  
        
    if isempty(fileArchive)
        ME = MException('XMRVariationMarginSpot:NoReportFile','No report: %s',fileStr);
        throw(ME);
    else
        fileStr = fullfile(fileArchive(1).folder,fileArchive(1).name);        
        valDate = fileStr(end-11:end-4); %valuation date (i.e., the day with the EoD position report)     
    end
    
    VM.report = readtable(fileStr); %VM report  
    VM.report = VM.report(ismember(VM.report.Precid,'T'),:); %keep only non-settled trades
    logfile = logfile.msg('Load report: %s / #rows: %d',fileArchive(1).name,size(VM.report,1));   
    
    try
       VM.value = cellfun(@str2num,VM.report.MarketValue); %variation margin 
    catch ME
       VM.value =VM.report.MarketValue; %variation margin
    end

    VM.sdate = datetime(datenum(VM.report.Psdate,'yyyymmdd'),'ConvertFrom','datenum'); %settlement date
    VM.cur = VM.report.Pcurat; %currency
    VM.qty = cellfun(@str2num,VM.report.Qty); %net volume    
    VM.comm = VM.report.Commodity; %commodity
    VM.comm(ismember(VM.comm,'NATGAS')) = {'NATURAL GAS'};
    VM.comm(ismember(VM.comm,'EMISSIONS')) = {'EMISSION'};
        
    VM.code = VM.report.Psdsc1; %commodity code (specified in ECC SMSS XML Report Specification)
    VM.codeSplit = cellfun(@(x) strsplit(x,'_'),VM.code,'UniformOutput',false);    
    VM.exch = cellfun(@(x) x(:,1),VM.codeSplit); %exchange
    VM.type = cellfun(@(x) x(:,2),VM.codeSplit); %transaction type
    VM.type(ismember(VM.type,{'IT0','IT1','IT2','IT3'})) = {'ITx'};

    %% Complete information in POS structure from the other file & ALD   
    indV = 0;
    allType = unique(VM.type);    
    for k=1:length(allType)
        indexVM = ismember(VM.type,allType{k});       
        allCode = unique(VM.code(indexVM));       
        for j=1:numel(allCode)
            indexVAL = indexVM & ismember(VM.code,allCode{j});

            indV = indV+1;
            VAL.date{indV,1} = datestr(datenum(valDate,'yyyymmdd')); %valuation date
            VAL.cur(indV,1) = unique(VM.cur(indexVAL)); %currency
            VAL.exch{indV,1} = 'SPOT'; %exchange 
           
            VAL.comm(indV,1) = unique(VM.comm(indexVAL)); 
            switch allType{k}
                case 'ST'
                    VAL.market{indV,1} = 'Spot'; 
                case 'IT'
                    VAL.market{indV,1} = 'Intraday continuous'; 
                case 'ITx'
                    VAL.market{indV,1} = 'Intraday auction'; 
                case 'FE'
                    VAL.market{indV,1} = 'Futures expiry';
            end    
                               
            VAL.strike{indV,1} = '';
            VAL.optType{indV,1} = '';
               
            VAL.vm(indV,1) = sum(VM.value(indexVAL)); %variation margin
            VAL.netqty(indV,1) = sum(VM.qty(indexVAL)); %net quantity
            VAL.delmonth{indV,1} = datestr(dateshift(unique(VM.sdate(indexVAL)),'start','month'));
            VAL.contr{indV,1} = allCode{j}; %TSO                
        end
    end
    
    %% Check for EUA settlement 
    ltd = fetch(conn,['select unique T.timeperiod from allegro.terminationschedule T where T.calendarname = ''ICE_ENDEXEUACO2 EUA'''],'DataReturnFormat','cellarray'); %HORIZON SQL
    ltd = datenum(sortrows(ltd));
    ltd = ltd(ltd==datenum(valDate,'yyyymmdd'));   
    if ~isempty(ltd)
        %% Determine report file from archive & extract basic columns
        fileArchive = UtilFilesOnArchive(configSG.path,reportDate,today+1); %search BKW_Position on the SocGenArchive
        fileStr = [configVM.position,valDate,'.csv']; %fileStr to keep
        for i=size(fileArchive,1):-1:1
            if ~any(strfind(fileArchive(i).name,fileStr)) || numel(fileArchive(i).name) ~= 25 %correct length of the file           
                fileArchive(i,:)=[];            
            end    
        end  
        
        if isempty(fileArchive)
            ME = MException('XMRVariationMarginSpot:NoReportFile','No report: %s',fileStr);
            throw(ME);
        else
            fileStr = fullfile(fileArchive(1).folder,fileArchive(1).name);        
        end

        EUA.report = readtable(fileStr); %VM report  
        indEUA = ismember(EUA.report.Exchange_Code,'C') & ismember(str2double(EUA.report.Mat_Year),year(ltd)) & ismember(str2double(EUA.report.Mat_Month),month(ltd));            
        EUA.report = EUA.report(indEUA,:);                
        logfile = logfile.msg('Load report: %s / #rows for EUA: %d',fileArchive(1).name,size(EUA.report,1));   
         
        if ~isempty(EUA.report)
            EUA.date = EUA.report.COB; %valuation date            
            EUA.code = EUA.report.Exchange_Code; %combined commodity code
            EUA.cur = EUA.report.Original_Currency1; %currency             
            EUA.buysell = repmat(1,size(EUA.code));
            EUA.buysell(ismember(EUA.report.Buy_Sell,'Sell'))=-1;
            EUA.qty = EUA.report.Qty .* EUA.buysell; %net quantity
            EUA.vol = EUA.report.Volume .* EUA.buysell; %net volume
            EUA.price = EUA.report.Sett_Price; %settlement price
                
            indV = indV+1;
            VAL.date{indV,1} = datestr(datenum(valDate,'yyyymmdd')); %valuation date
            VAL.cur(indV,1) = unique(EUA.cur); %currency
            VAL.exch{indV,1} = 'SPOT'; %exchange            
            VAL.comm{indV,1} = 'EMISSION'; %commodity 
            VAL.market{indV,1} = 'EUA settlement'; %market
            VAL.strike{indV,1} = '';
            VAL.optType{indV,1} = '';               
            VAL.vm(indV,1) = -sum(EUA.vol.*EUA.price); %variation margin
            VAL.netqty(indV,1) = sum(EUA.qty); %net quantity
            VAL.delmonth{indV,1} = datestr(dateshift(unique(EUA.date),'start','month'));
            VAL.contr(indV,1) = unique(EUA.code);                    
        end
    end
        
    %% Generate detailed initial margin table & write to csv file
    vmFinal = [VAL.date,VAL.cur,VAL.exch,VAL.comm,VAL.market,VAL.delmonth,VAL.contr,VAL.optType,VAL.strike,num2cell(VAL.netqty),num2cell(VAL.vm)];
    vmFinal([vmFinal{:,11}]'==0,:) = []; %remove lines for which VM are all zero                 

    logfile = XMRWriteCSV(vmFinal,valDate,[configSG.csv,configVM.csv_vm_spot],{'ValuationDate','Currency','Exchange','Commodity','Market','DeliveryMonth','ContractCode','OptionType','OptionStrike','NetContracts','VariationMargin'},logfile);                    

    %% Output for DB
    vmOutput = vmFinal(:,[1,6,2,3,4,5,7,11]);   
end