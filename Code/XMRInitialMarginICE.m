function [imICE,logfile] = XMRInitialMarginICE(valDate,startDate,limits,margin,config,conn,logfile)
%% XMRInitialMarginICE reads and formats the ICE IM from Nmargin-CSV
%
% [imICE,logfile] = XMRInitialMarginICE(valDate,startDate,limits,margin,config,conn,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   startDate (double): 1-Jan in the year of valDate
%   config (struct): configfile
%   conn (connection): DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   imICE (cell): ICE initial margin table
%   - imICE(:,1): valuation date
%   - imICE(:,2): valuation date
%   - imICE(:,3): currency
%   - imICE(:,4): exchange
%   - imICE(:,5): commodity - 'ALL'
%   - imICE(:,6:7): place holder
%   - imICE(:,8): total IM from ICE
%   logfile (FileLogger): logfile

    configIM = config.initial_margin;
    configSG = config.report;

    cur = strsplit(configSG.currency,';'); %currencies
    imICE = struct(); %initialization
    
    %% Determine report file from archive & extract basic columns
    fileArchive = UtilFilesOnArchive(configSG.path,startDate,now); %search BKW_Position files on the the SocGenArchive
    for i=size(fileArchive,1):-1:1
        if ~any(strfind(fileArchive(i).name,configIM.ice)) || numel(fileArchive(i).name)~=20 %correct length of the file; 
            fileArchive(i,:)=[];   
        end
    end
     
    isLastFile = false;    
    fileStr = [datestr(valDate,'yyyymmdd'),configIM.ice,'.csv'];
    for i=size(fileArchive,1):-1:1            
        if any(strfind(fileArchive(i).name,fileStr)) %BKW_Position file on valDate
            isLastFile = true; 
        end                
        if ~any(strfind(fileArchive(i).name,[configIM.ice])) || datenum(fileArchive(i).name(1:8),'yyyymmdd') ~= valDate %all BKW_Position files in yyyymm before valDate
            fileArchive(i,:)=[];   
        end            
    end
   
    if ~isLastFile %there is no new SocGen file
        logfile = logfile.err('No report: %s / use previous'' day values',fileStr);     
        
    else %there is a new SocGen file         
        for i=size(fileArchive,1):-1:1  %loop over all days in the current month
            clear('ICE');
            ICE.file = fullfile(fileArchive(i).folder,fileArchive(i).name);
            ICE.report = readtable(ICE.file); %ICE report                
            logfile = logfile.msg('Load report: %s / #rows: %d',ICE.file,size(ICE.report,1));
           
            indICE = contains(ICE.report.Algorithm, 'ICE'); % only select ICE IM
            
            ICE.date = cellstr(datestr(ICE.report.TradeDate(indICE),'dd-mmm-yyyy')); %valuation date
            ICE.cur = ICE.report.CurrencyCode(indICE); %currency
            ICE.exch =  repmat({'ICE'}, size(ICE.report.Algorithm(indICE))); %identifier for exchange
            ICE.IM = cellfun(@(x) str2double(strip(x))  ,ICE.report.TotalInitialMargin(indICE)  ,'UniformOutput'  ,false); %variation margin
            ICE.acc= ICE.report.Account(indICE); %account
            
            % Formating 
            PH = repmat({''}, size(ICE.report.Algorithm(indICE))); % place holder
            ExchId = repmat({'ICE'}, size(ICE.report.Algorithm(indICE))); % exchange
            CommID = repmat({'ALL'}, size(ICE.report.Algorithm(indICE))); % commodity

            %% select ICE IM and format
            imICE = [ICE.date, ICE.date, ICE.cur, ExchId, CommID, PH, PH, ICE.IM];

        end

        logfile = logfile.succ('ICE IM from %s', fileStr);   

    end
end