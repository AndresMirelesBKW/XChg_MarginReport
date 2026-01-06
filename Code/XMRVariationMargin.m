function [vmFinal,mtmFinal,logfile] = XMRVariationMargin(valDate,startDate,limits,margin,config,conn,logfile)
%% XMRVariationMargin computes the variation margin table (month-to-date and rolling)
%
% [vmFinal,mtmFinal,logfile] = XMRVariationMargin(valDate,startDate,limits,margin,config,conn,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   startDate (double): 1-Jan in the year of valDate
%   limits (cell): corporate limits
%   margin (cell): margin details
%   config (struct): configfile
%   conn (connection): DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   vmFinal (cell): month variation margin table
%   - vmFinal(:,1): valuation date
%   - vmFinal(:,2): limit code (e.g., VM_MTD_EUR)
%   - vmFinal(:,3): limit name (e.g., Month-Variation Margin in EUR)
%   - vmFinal(:,4): limit category (LIQ)
%   - vmFinal(:,5): limit unit (e.g., EUR)
%   - vmFinal(:,6): current value
%   - vmFinal(:,7): delta to the previous day
%   - vmFinal(:,8): upper limit (from ALD)
%   - vmFinal(:,9): lower limit (from HZN)
%   mtmFinal (cell): rolling variation margin table
%   - mtmFinal(:,1): valuation date
%   - mtmFinal(:,2): limit code (e.g., VM_ROLLING_EUR)
%   - mtmFinal(:,3): limit name (e.g., Total-Variation Margin in EUR)
%   - mtmFinal(:,4): limit category (LIQ)
%   - mtmFinal(:,5): limit unit (e.g., EUR)
%   - mtmFinal(:,6): current value
%   - mtmFinal(:,7): delta to the previous day
%   - mtmFinal(:,8): upper limit (from HZN)
%   - mtmFinal(:,9): lower limit (from HZN)
%   logfile (FileLogger): logfile

    configVM = config.variation_margin;
    configSG = config.report;

    cur = strsplit(configSG.currency,';'); %currencies
    accMtm = configVM.rolling; %account name  
    accVm = configVM.mtd; %account name
    mtmFinal = []; %initialization
    vmFinal = []; %initialization
    
    %% Determine report file from archive & extract basic columns
    fileArchive = UtilFilesOnArchive(configSG.path,startDate,now); %search BKW_Position files on the the SocGenArchive
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,[configVM.position,num2str(year(startDate))])) || numel(fileArchive(i).name)~=25 %correct length of the file; 
            fileArchive(i,:)=[];   
        end
    end
     
    isLastFile = false;    
    fileStr = [configVM.position,datestr(valDate,'yyyymmdd'),'.csv'];
    for i=size(fileArchive,1):-1:1            
        if any(strfind(fileArchive(i).name,fileStr)) %BKW_Position file on valDate
            isLastFile = true; 
        end                
        if ~any(strfind(fileArchive(i).name,[configVM.position,datestr(valDate,'yyyymm')])) || datenum(fileArchive(i).name(14:21),'yyyymmdd') > valDate %all BKW_Position files in yyyymm before valDate
            fileArchive(i,:)=[];   
        end            
    end
   
    if ~isLastFile %there is no new SocGen file
        logfile = logfile.err('No report: %s / use previous'' day values',fileStr);     

        %% Reproduce rolling variation margin table from the day before       
        for i=1:numel(cur)
            limit_code = strrep(accMtm,'%cur%',cur{i});
            indexLimit = ismember(limits(:,1),limit_code);
            indexMargin = ismember(margin(:,2),limit_code);
            if any(indexMargin)&&~isempty(margin{indexMargin,3})
                value = margin{indexMargin,3};
                delta = 0;
                mtmFinal = [mtmFinal;{valDate,limits{indexLimit,1:2},configVM.limit_category,cur{i},value,delta,limits{indexLimit,3:4}}];
                logfile = logfile.succ('%s | %s | %d',limits{indexLimit,1:2},value);
            end
        end  
        
        %% Reproduce month variation margin table from the day before               
        for i=1:numel(cur)
            limit_code = strrep(accVm,'%cur%',cur{i});
            indexLimit = ismember(limits(:,1),limit_code);
            indexMargin = ismember(margin(:,2),limit_code);
            if any(indexMargin)&&~isempty(margin{indexMargin,3})
                if eomdate(valDate-1) == valDate-1 %on the first of the month, there is no monthly variation margin paid yet
                    value = 0;
                    delta = -margin{indexMargin,3};
                else
                    value = margin{indexMargin,3};
                    delta = 0;
                end                    
                vmFinal = [vmFinal;{valDate,limits{indexLimit,1:2},configVM.limit_category,cur{i},value,delta,limits{indexLimit,3:4}}];
                logfile = logfile.succ('%s | %s | %d',limits{indexLimit,1:2},value);
            end
        end           
    else %there is a new SocGen file         
        for i=size(fileArchive,1):-1:1  %loop over all days in the current month
            clear('POS','var');
            POS.file = fullfile(fileArchive(i).folder,fileArchive(i).name);
            POS.report = readtable(POS.file); %POS report                
            logfile = logfile.msg('Load report: %s / #rows: %d',POS.file,size(POS.report,1));
           
            POS.date = POS.report.COB; %valuation date
            POS.cur = POS.report.Original_Currency1; %currency
            POS.exch = POS.report.Exchange; %exchange
            POS.value = POS.report.VM; %variation margin
            POS.prod = POS.report.ProductType; %product type (F/O)
            POS.mtm = POS.report.OTE; %MtM of open contracts
            POS.account = POS.report.Account; %account
            POS.contr = strcat(POS.report.ExchangeIdentifier(:),POS.report.FuturesCode(:)); %contract code
                 
            %% BEEXP/BEEXG quick fix
            indEEXG = cellfun(@(x) any(strfind(x,'G0B'))|any(strfind(x,'G3B')),POS.report.Exchange_Code);            
            POS.account(indEEXG) = {'BEEXG'};
            
            %% ICE Power DE/FR/IT quickfix
            if any(ismember(POS.contr,'7GAM') & (POS.report.Strike ~=0 ))
                indMO = ismember(POS.contr,'7GAM') & (POS.report.Strike ~=0 ); % find potential options to ICE Power
                POS.contr(indMO) = {'7GAMO'};
            end
            
            if any(ismember(POS.contr,'7GAI') & (POS.report.Strike ~=0 ))
                indMO = ismember(POS.contr,'7GAI') & (POS.report.Strike ~=0 ); % find potential options to ICE Power
                POS.contr(indMO) = {'7GAIO'};
            end
            
            if any(ismember(POS.contr,'7GIB') & (POS.report.Strike ~=0 ))
                indMO = ismember(POS.contr,'7G7GIBAM') & (POS.report.Strike ~=0 ); % find potential options to ICE Power
                POS.contr(indMO) = {'7GIBO'};
            end
            
            
            %% Complete information from HZN
            clear('VM','var');
            VM.contr = unique(POS.contr);

            [contracts,logfile] = XMRLoadContractsAllegro(conn,VM.contr,logfile);
            indexOPT = cell2mat(cellfun(@(x) any(strfind(x,'Option')),contracts(:,3),'UniformOutput',false)); %determine all contracts in HZN that are for options
            
            index = 0;
            for j=1:length(VM.contr)
                indexPOSTmp = ismember(POS.contr,VM.contr{j});
                indexVMTmp = ismember(contracts(:,5),VM.contr{j});
                
                prodPOS = unique(POS.prod(indexPOSTmp)); %check if there are futures/options under the same contract code
                for k=1:numel(prodPOS)
                    index = index + 1;
                    indexPOS = indexPOSTmp & ismember(POS.prod,prodPOS{k});
            
                    if prodPOS{k}=='F' %for futures
                        indexVM = indexVMTmp & ~indexOPT;        
                    elseif prodPOS{k}=='O' %for options
                        indexVM = indexVMTmp & indexOPT;
                    end                
                    VM.exch(index,1) = unique(contracts(indexVM,1)); %exchange (e.g., EEX)
                    VM.asset(index,1) = unique(contracts(indexVM,2)); %asset class (e.g., POWER)
                    VM.market(index,1) = unique(contracts(indexVM,3)); %market area (e.g., Power Phelix Base)
                    VM.date{index,1} = datestr(unique(POS.date(indexPOS))); %valuation date
                    VM.account(index,1) = unique(POS.account(indexPOS)); %account (e.g., BEEXP)        
                    VM.cur(index,1) = unique(POS.cur(indexPOS)); %currency (e.g., EUR)
                    VM.value(index,1) = sum(POS.value(indexPOS)); %daily variation margin
                    VM.mtm(index,1) = sum(POS.mtm(indexPOS)); %daily MtM of open contracts
                end
            end  
    
            %% Distinguish between the current variation margin & monthly variation margin
            if i==size(fileArchive,1) %current variation margin   
                VM.tmp = [VM.date,VM.account,VM.cur,VM.exch,VM.asset,VM.market,num2cell(VM.value),num2cell(VM.mtm)];
                [vmMonth,mtmDay] = XMRComputeVariationMarginTable(VM.tmp);

                %% Generate final MtM table          
                for i=1:numel(cur)
                    indexType = ismember(mtmDay(:,3),cur{i});
                    value = sum([mtmDay{indexType,7}]);
                
                    limit_code = strrep(accMtm,'%cur%',cur{i});
                    indexLimit = ismember(limits(:,1),limit_code);
                    indexMargin = ismember(margin(:,2),limit_code);

                    if ~any(indexMargin)||isempty(margin{indexMargin,3}) %if there is no value from the previous day: delta is the full value
                        delta = value;
                    else
                        delta = value - margin{indexMargin,3};
                    end                    
                    
                    mtmFinal = [mtmFinal;{valDate,limits{indexLimit,1:2},configVM.limit_category,cur{i},value,delta,limits{indexLimit,3:4}}];
                    logfile = logfile.succ('%s | %s | %d',limits{indexLimit,1:2},value);   
                end            
            else
                VM.tmp = [VM.date,VM.account,VM.cur,VM.exch,VM.asset,VM.market,num2cell(VM.value),num2cell(VM.mtm)];
                [vmTmp,~] = XMRComputeVariationMarginTable(VM.tmp);
                 
                for k=1:size(vmTmp,1)
                    indexProd = ismember(vmMonth(:,6),vmTmp{k,6});
                    if sum(indexProd)==1
                        vmMonth{indexProd,end} = vmMonth{indexProd,end} + vmTmp{k,end};
                    else
                        vmMonth = [vmMonth;{datestr(valDate,'yyyy-mm-dd'),vmTmp{k,2:end}}];
                    end
                end
            end
        end
    
        %% Generate month variation margin tables
        for i=1:numel(cur)
            indexType = ismember(vmMonth(:,3),cur{i});
            value = sum([vmMonth{indexType,7}]);
                
            limit_code = strrep(accVm,'%cur%',cur{i});
            indexLimit = ismember(limits(:,1),limit_code);
            indexMargin = ismember(margin(:,2),limit_code);

            if ~any(indexMargin)||isempty(margin{indexMargin,3}) %if there is no value from the previous day: delta is the full value
                delta = value;
            else
                delta = value - margin{indexMargin,3};
            end                  
            
            vmFinal = [vmFinal;{valDate,limits{indexLimit,1:2},configVM.limit_category,cur{i},value,delta,limits{indexLimit,3:4}}];
            logfile = logfile.succ('%s | %s | %d',limits{indexLimit,1:2},value);   
        end
    end
end