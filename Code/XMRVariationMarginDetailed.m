function [vmOutput,logfile] = XMRVariationMarginDetailed(valDate,reportDate,config,conn,logfile)
%% XMRVariationMarginDetailed computes the detailed variation margin table (for csv)
%
% [vmOutput,logfile] = XMRVariationMarginDetailed(valDate,reportDate,config,conn,logfile)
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
    fileArchive = UtilFilesOnArchive(configSG.path,reportDate,today+1); %search BKW_Position on the SocGenArchive
    fileStr = [configVM.position,datestr(valDate,'yyyymmdd'),'.csv']; %fileStr to keep
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,fileStr)) || numel(fileArchive(i).name) ~= 25 %correct length of the file           
            fileArchive(i,:)=[];            
        end    
    end  
        
    if isempty(fileArchive)
        ME = MException('XMRVariationMarginDetailed:NoReportFile','No report: %s',fileStr);
        throw(ME);
    else
        fileStr = fullfile(fileArchive(1).folder,fileArchive(1).name);        
        valDate = fileStr(end-11:end-4); %valuation date (i.e., the day with the EoD position report)     
    end
    
    VM.report = readtable(fileStr); %VM report  
    VM.report = sortrows(VM.report,{'Exchange_Product_Description','Mat_Year','Mat_Month'});
    logfile = logfile.msg('Load report: %s / #rows: %d',fileArchive(1).name,size(VM.report,1));   

    VM.date = VM.report.COB; %valuation date
    VM.value = VM.report.VM; %variation margin 
    VM.contr = strcat(VM.report.ExchangeIdentifier(:),VM.report.FuturesCode(:)); %contract code
    VM.code = VM.report.Exchange_Code; %combined commodity code
    VM.cur = VM.report.Original_Currency1; %currency
    
    VM.buysell = repmat(1,size(VM.contr));
    VM.buysell(ismember(VM.report.Buy_Sell,'Sell'))=-1;
    VM.qty = VM.report.Qty .* VM.buysell; %net volume
      
    VM.mat = strcat(VM.report.Mat_Year(:),VM.report.Mat_Month); %contract year/month
    VM.strike = VM.report.Strike; %strike
    VM.isOpt = VM.report.Strike ~= 0; %true for options
    if any(VM.isOpt)
        VM.typeOpt = VM.report.CallPut; %option type (Call/Put)
    else
        VM.typeOpt = repmat(cellstr(''),size(VM.isOpt));        
    end
    VM.prod = VM.report.ProductType; %product type (Future/Option)
    VM.comb = strcat(VM.mat,VM.typeOpt,num2str(VM.strike)); %combined code: maturity/option type/strike
    
    %% ICE Power DE/FR/IT quickfix
    if any(ismember(VM.contr,'7GAM') & (VM.strike ~=0 ))
        indMO = ismember(VM.contr,'7GAM') & (VM.strike ~=0 ); % find potential options to ICE Power
        VM.contr(indMO) = {'7GAMO'};
    end

    if any(ismember(VM.contr,'7GAI') & ((VM.strike ~=0 )))
        indMO = ismember(VM.contr,'7GAI') & (VM.strike ~=0 ); % find potential options to ICE Power
        VM.contr(indMO) = {'7GAIO'};
    end

    if any(ismember(VM.contr,'7GIB') & (VM.strike ~=0 ))
        indMO = ismember(VM.contr,'7G7GIBAM') & (VM.strike ~=0 ); % find potential options to ICE Power
        VM.contr(indMO) = {'7GIBO'};
    end
    
    %% Complete information in VM structure from the other file & HZN     
    allContr = unique(VM.contr);
    [contracts,logfile] = XMRLoadContractsAllegro(conn,allContr,logfile);
    indexOPT = cell2mat(cellfun(@(x) any(strfind(x,'Option')),contracts(:,3),'UniformOutput',false)); %determine all contracts in HZN that are for options
  
    VAL = struct();
    indV = 0;
    for k=1:length(allContr)
        indexVMTmp = ismember(VM.contr,allContr{k});
        indexVALTmp = ismember(contracts(:,5),allContr{k});
        
        prodVM = unique(VM.prod(indexVMTmp)); %check if there are futures/options with the same contract code
        for j=1:numel(prodVM)
            
            if prodVM{j}=='O' %for options
                indexVAL = indexVALTmp & indexOPT; 
                indexVM = indexVMTmp & VM.isOpt;                     
            elseif prodVM{j}=='F' %for futures
                indexVAL = indexVALTmp & ~indexOPT;
                indexVM = indexVMTmp & ~VM.isOpt;
            end
            
            rowsVM = unique(VM.comb(indexVM));             
            for i=1:numel(rowsVM)
                indV = indV + 1;
                indI = indexVM & ismember(VM.comb,rowsVM{i});
                       
                VAL.date{indV,1} = datestr(unique(VM.date(indexVM))); %valuation date
                VAL.cur(indV,1) = unique(VM.cur(indI)); %currency
                VAL.exch(indV,1) = unique(contracts(indexVAL,1)); %exchange (e.g., EEX)
                VAL.comm(indV,1) = unique(contracts(indexVAL,2)); %commodity (e.g., POWER)
                VAL.market(indV,1) = unique(contracts(indexVAL,3)); %market area (e.g., Power Phelix Base)
            
                if any(strcmpi(contracts(indexVAL,2),'POWER')) || prodVM{j}=='O' %asset class is POWER or option
                    VAL.granul{indV,1} = contracts{indexVAL,4}; %actual granularity (e.g., M)
                elseif any(strcmpi(contracts(indexVAL,2),'NATURAL GAS')) && any(strcmpi(contracts(indexVAL,1),'EEX')) %asset class is NATURAL GAS on EEX
                    VAL.granul{indV,1} = contracts{indexVAL,4}; %actual granularity (YSQM)
                else
                    VAL.granul{indV,1} = 'M'; %default: M
                end
                
                VAL.contr(indV,1) = unique(contracts(indexVAL,6));               
                if prodVM{j}=='O'                   
                    VAL.strike{indV,1} = unique(VM.strike(indI));
                    VAL.optType(indV,1) = unique(VM.typeOpt(indI));
                    VAL.contr{indV,1} = strcat(VAL.contr{indV,1},'_',VAL.optType{indV,1},num2str(VAL.strike{indV,1}));                      
                else
                    VAL.strike{indV,1} = '';
                    VAL.optType{indV,1} = '';
                end
                     
                VAL.vm(indV,1) = sum(VM.value(indI));
                VAL.netqty(indV,1) = sum(VM.qty(indI));
                VAL.delmonth{indV,1} = datestr(datenum(unique(VM.mat(indI)),'yyyymm'));
            end
        end
    end

    %% Generate detailed initial margin table & write to csv file
    vmFinal = [VAL.date,VAL.cur,VAL.exch,VAL.comm,VAL.market,VAL.delmonth,VAL.granul,VAL.contr,VAL.optType,VAL.strike,num2cell(VAL.netqty),num2cell(VAL.vm)];
    vmFinal([vmFinal{:,12}]'==0,:) = []; %remove lines for which VM are all zero                 

    %% partitioning of quarters/years
    isCascade = find(ismember(vmFinal(:,7),{'Q','S','Y'}))';
    for i=isCascade
        if vmFinal{i,7} == 'Q'
            num = 3;
        elseif vmFinal{i,7} == 'S'
            num = 6;
        elseif vmFinal{i,7} == 'Y'
            num = 12;
        end
        vmTmp = vmFinal(i,:);
        vmTmp{7} = 'M';
        vmTmp{end} = vmTmp{end}/num; %partition margin to months
        monthTmp = dateshift(datetime(vmTmp{6}),'start','month',0:num-1); %start months
        for j=1:num
            vmTmp{6} = datestr(monthTmp(j));
            vmFinal(end+1,:) = vmTmp;
        end
    end
    vmFinal(ismember(vmFinal(:,7),{'Q','S','Y'}),:) = []; %remove the cascading lines
    vmFinal(:,7) = []; %remove the granularity column
    vmFinal = sortrows(vmFinal,[3,5]);
        
    logfile = XMRWriteCSV(vmFinal,valDate,[configSG.csv,configVM.csv_vm],{'ValuationDate','Currency','Exchange','Commodity','Market','DeliveryMonth','ContractCode','OptionType','OptionStrike','NetContracts','VariationMargin'},logfile);                    

    %% Output for DB
    vmOutput = vmFinal(:,[1,6,2,3,4,5,7,11]);   
end