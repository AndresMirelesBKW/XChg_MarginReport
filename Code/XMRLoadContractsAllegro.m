function [contractDetails,logfile] = XMRLoadContractsAllegro(conn,contracts,logfile)
%% XMRLoadContractsAllegro loads contract details from the Allegro DB 
%
% [contractDetails,logfile] = XMRLoadContractsAllegro(conn,contracts,logfile)
%
% INPUT:
%   conn (connection): DB connection 
%   contracts (cell): contracts in the IM report file
%   logfile (FileLogger): logfile
% OUTPUT:
%   contractDetails (cell): contract details from Allegro
%   - contractDetail(:,1): exchange (e.g., EEX)
%   - contractDetail(:,2): asset class (e.g., POWER)
%   - contractDetail(:,3): market area (e.g., Power Phelix Base) 
%   - contractDetail(:,4): granulartiy (e.g., W)
%   - contractDetail(:,5): contract (e.g., 19CO)
%   - contractDetail(:,6): exchange code (e.g., C)
%   logfile (FileLogger): logfile

    searchString = '('; %start of the valid SQL string
    for k = 1:length(contracts) %loop over all contracts
        searchString = [searchString,strcat('''',contracts{k},''''),','];
    end
    searchString = [searchString(1:end-1),')']; %end of the valid SQL string (remove the last comma and add a closing bracket)
            
    contractDetails = fetch(conn,['select unique EP.exchange,L.producttype,EP.product,T.bkw_timedim,T.bkw_contractcode,T.bkw_exchangecode,T.timeperiod '... 
                                'from allegro.exchproduct EP, allegro.location L, allegro.terminationschedule T '...
                                'where EP.marketarea = L.location '...
                                'and EP.calendarname = T.calendarname '...
                                'and T.bkw_contractcode IN ' searchString],'DataReturnFormat','cellarray'); %HORIZON SQL

    contractDetails(cellfun(@(x) any(strfind(x,'WKEND')),contractDetails(:,end)),4) = {'H'}; %categorize weekend
    contractDetails(cellfun(@(x) any(strfind(x,'Summer'))|any(strfind(x,'Winter')),contractDetails(:,end)),4) = {'S'}; %categorize seasons
                 
    contractDetails = table2cell(unique(cell2table(contractDetails(:,1:end-1)),'rows'));     
    logfile = logfile.msg('Determine %d product codes from %s',size(contractDetails,1),conn.DataSource);
end