function [imOutput,logfile] = XMRInitialMarginDetailed(valDate,reportDate,config,conn,logfile)
%% XMRInitialMarginDetailed computes the detailed initial margin table (for csv)
%
% [imOutput,logfile] = XMRInitialMarginDetailed(valDate,reportDate,config,conn,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   reportDate (double): monitoring date 
%   config (struct): configfile
%   conn (connection): DB connection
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
    
    %% Determine report file from archive & extract basic columns
    fileArchive = UtilFilesOnArchive(configSG.path,reportDate,today+1); %search BKW_MarginBreakdown on the SocGenArchive
    fileStr = [configIM.margin,datestr(valDate,'yyyymmdd'),'.csv']; %fileStr to keep
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,fileStr)) || numel(fileArchive(i).name) ~= 32 %correct length of the file           
            fileArchive(i,:)=[];            
        end    
    end  
        
    if isempty(fileArchive)
        ME = MException('SGMInitialMarginDetailed:NoReportFile','No report: %s',fileStr);
        throw(ME);
    else
        fileStr = fullfile(fileArchive(1).folder,fileArchive(1).name);        
        valDate = fileStr(end-11:end-4); %valuation date (i.e., the day with the EoD margin report)     
    end
    
    IM.report = readtable(fileStr); %IM report  
    IM.report(IM.report.InitialMargin==0,:) = []; %delete rows without initial margin
    
    if any(ismember(IM.report.ExchangeCode,'7L')) %Nasdaq IM reports are not down to the single contract level
        indNDQ = ismember(IM.report.ExchangeCode,'7L');
        imTmp = IM.report(find(indNDQ,1),:);
        imTmp.FutureCode = 'N2'; %Nordic Power Month Futures (artificial proxy)
        imTmp.ContractYearMonth = datestr(now,'yyyymm'); %current month
        imTmp.InitialMargin = sum(IM.report.InitialMargin(indNDQ)); %sum over all contributions
        IM.report = [IM.report(~indNDQ,:);imTmp];
    end
    
    if any(ismember(IM.report.CombinedCommodityCode,'IGA') & ismember(IM.report.ExchangeCode,'19')) %Wrong lines for ICE PSV futures if (a) future is delivered but (b) no other front futures are in the books
        indIGA = ismember(IM.report.CombinedCommodityCode,'IGA') & ismember(IM.report.ExchangeCode,'19');      
        imTmp = IM.report(find(indIGA,1),:);
        imTmp.ExchangeCode = '7G'; 
        imTmp.FutureCode = 'PB';
        imTmp.ContractYearMonth = datestr(now,'yyyymm'); %current month
        IM.report = [IM.report(~indIGA,:);imTmp];
    end
       
    IM.report = sortrows(IM.report,{'CombinedCommodityCode','ContractYearMonth'});
    logfile = logfile.msg('Load report: %s / #rows: %d',fileArchive(1).name,size(IM.report,1));   

    IM.date = IM.report.SystemBusinessDate; %valuation date
    IM.value = IM.report.InitialMargin; %initial margin 
    IM.contr = strcat(IM.report.ExchangeCode(:),IM.report.FutureCode(:)); %contract code
    IM.code = IM.report.CombinedCommodityCode; %combined commodity code
    IM.cur = IM.report.Currency; %currency
    IM.qty = IM.report.Quantity; %net volume
    IM.mat = IM.report.ContractYearMonth; %contract year/month
    IM.strike = IM.report.Strike; %strike
    IM.isOpt = IM.report.Strike ~= 0; %true for options
    IM.typeOpt = IM.report.SubType; %option type (Call/Put)

    IM.prod = repmat('F',size(IM.contr));
    IM.prod(IM.isOpt) = 'O'; 
    IM.prod = cellstr(IM.prod); %product type (Future/Option)
     
    %% Complete information in IM structure from the other file & HZN     
    allContr = unique(IM.contr);
    
    if any(ismember(IM.contr,'7GAM') & IM.isOpt)
        indMO = ismember(IM.contr,'7GAM') & IM.isOpt; % find potential options to ICE Power German
        IM.contr(indMO) = {'7GAMO'};
    end
    
    if any(ismember(IM.contr,'7GAI') & IM.isOpt)
        indMO = ismember(IM.contr,'7GAI') & IM.isOpt; % find potential options to ICE Power French
        IM.contr(indMO) = {'7GAIO'};
    end
    
    if any(ismember(IM.contr,'7GIB') & IM.isOpt)
        indMO = ismember(IM.contr,'7GIB') & IM.isOpt; % find potential options to ICE Power Italian
        IM.contr(indMO) = {'7GIBO'};
    end
    
    [contracts,logfile] = XMRLoadContractsAllegro(conn,allContr,logfile);    
    indexOPT = cell2mat(cellfun(@(x) any(strfind(x,'Option')),contracts(:,3),'UniformOutput',false)); %determine all contracts in HZN that are for options
  
    VAL = struct();
    indV = 0;
    for k=1:length(allContr)
        indexIMTmp = ismember(IM.contr,allContr{k});
        indexVALTmp = ismember(contracts(:,5),allContr{k});
        
        prodIM = unique(IM.prod(indexIMTmp)); %check if there are futures/options with the same contract code
        for j=1:numel(prodIM)
            
            if prodIM{j}=='O' %for options
                indexVAL = indexVALTmp & indexOPT; 
                indexIM = indexIMTmp & IM.isOpt;
            elseif prodIM{j}=='F' %for futures
                indexVAL = indexVALTmp & ~indexOPT;
                indexIM = indexIMTmp & ~IM.isOpt;
            end
            
            rowsIM = find(indexIM);
            for i=1:numel(rowsIM)
                indV = indV + 1;
                indI = rowsIM(i);

                VAL.date{indV,1} = datestr(IM.date(indI)); %valuation date
                VAL.cur(indV,1) = IM.cur(indI); %currency
                VAL.exch(indV,1) = unique(contracts(indexVAL,1)); %exchange (e.g., EEX)
                VAL.comm(indV,1) = unique(contracts(indexVAL,2)); %commodity (e.g., POWER)
                VAL.market(indV,1) = unique(contracts(indexVAL,3)); %market area (e.g., Power Phelix Base)
            
                if any(strcmpi(contracts(indexVAL,2),'POWER')) || prodIM{j}=='O' %asset class is POWER or options
                    VAL.granul{indV,1} = contracts{indexVAL,4}; %actual granularity (e.g., M)
                elseif any(strcmpi(contracts(indexVAL,2),'NATURAL GAS')) && any(strcmpi(contracts(indexVAL,1),'EEX')) %asset class is NATURAL GAS on EEX
                    VAL.granul{indV,1} = contracts{indexVAL,4}; %actual granularity (YSQM)
                else    
                    VAL.granul{indV,1} = 'M'; %default: M
                end

                VAL.contr(indV,1) = unique(contracts(indexVAL,6));  
                if strcmpi(VAL.contr(indV,1),'ENOAFUTBLM'); VAL.contr{indV,1} = 'ENOFUTBL'; end %NASDAQ
                
                if prodIM{j}=='O'
                    VAL.strike{indV,1} = unique(IM.strike(indI));
                    VAL.optType(indV,1) = unique(IM.typeOpt(indI));
                    VAL.contr{indV,1} = strcat(VAL.contr{indV,1},'_',VAL.optType{indV,1},num2str(VAL.strike{indV,1}));  
                else
                    VAL.strike{indV,1} = '';
                    VAL.optType{indV,1} = '';
                end
                     
                VAL.im(indV,1) = fix(IM.value(indI));
                VAL.netqty(indV,1) = IM.qty(indI);     
                VAL.delmonth{indV,1} = datestr(datenum(IM.mat{indI},'yyyymm'));
            end
        end
    end

    %% Generate detailed initial margin table & write to csv file
    imFinal = [VAL.date,VAL.cur,VAL.exch,VAL.comm,VAL.market,VAL.delmonth,VAL.granul,VAL.contr,VAL.optType,VAL.strike,num2cell(VAL.netqty),num2cell(VAL.im)];
    imFinal([imFinal{:,12}]'==0,:) = []; %remove lines for which netqty/IM are all zero                 

    %% partitioning of quarters/years
    isCascade = find(ismember(imFinal(:,7),{'Q','S','Y'}))';
    for i=isCascade
        if imFinal{i,7} == 'Q'
            num = 3;
        elseif imFinal{i,7} == 'S'
            num = 6;
        elseif imFinal{i,7} == 'Y'
            num = 12;
        end
        imTmp = imFinal(i,:);
        imTmp{7} = 'M';
        imTmp{end} = imTmp{end}/num; %partition margin to months
        monthTmp = dateshift(datetime(imTmp{6}),'start','month',0:num-1); %start months
        for j=1:num
            imTmp{6} = datestr(monthTmp(j));
            imFinal(end+1,:) = imTmp;
        end
    end
    imFinal(ismember(imFinal(:,7),{'Q','S','Y'}),:) = []; %remove the cascading lines
    imFinal(:,7) = []; %remove the granularity column
    imFinal = sortrows(imFinal,[3,5]);
        
    logfile = XMRWriteCSV(imFinal,valDate,[configSG.csv,configIM.csv_im],{'ValuationDate','Currency','Exchange','Commodity','Market','DeliveryMonth','ContractCode','OptionType','OptionStrike','NetContracts','InitialMargin'},logfile);                    

    %% Output for DB
    imOutput = imFinal(:,[1,6,2,3,4,5,7,11]);    
end