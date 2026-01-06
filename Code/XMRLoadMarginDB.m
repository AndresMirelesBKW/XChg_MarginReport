function [marginDetails,logfile] = XMRLoadMarginDB(valDate,cur,limitCategory,configDB,conn,logfile)
%% SGMLoadMarginDB loads the 7 previous days of computed margins from the DB 
%
% [marginDetails,logfile] = XMRLoadMarginDB(valDate,cur,limitCategory,configDB,conn,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   cur (cell): currencies (EUR,USD,GBP)
%   limitCategory (str): limit category on the DB
%   configDB (struct): configfile 
%   conn (connection: DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   marginDetails (cell): margin details from RiskDB
%   - marginDetails(:,1): valuation date 
%   - marginDetails(:,2): limit code (e.g., IM_EUR_CORPORATE)
%   - marginDetails(:,3): value on valuation date
%   logfile (FileLogger): logfile

    dateFrom = strcat('''',datestr(valDate-7,'dd.mm.yyyy'), '''');
    dateTo = strcat('''',datestr(valDate,'dd.mm.yyyy'), '''');
    formatDB = strcat('''','dd.mm.yyyy', '''');       

    limitCategory = ['''',limitCategory,'''']; %valid SQL string        
        
    searchString = '('; %start of the valid SQL string
    for k = 1:length(cur) %loop over all contracts
        searchString = [searchString,strcat('''',cur{k},''''),','];
    end
    searchString = [searchString(1:end-1),')']; %end of the valid SQL string (remove the last comma and add a closing bracket)        
        
    marginDetails = fetch(conn,['select L.valuationdate,L.limit_code,L.current_value '...
                                'from ' configDB.limit ' L '...
                                'where L.limit_unit IN ' searchString ...
                                'and L.limit_category = ' limitCategory ... 
                                'and L.valuationdate >= to_date(',dateFrom,',',formatDB,')'...
                                'and L.valuationdate < to_date(',dateTo,',',formatDB,')'],...
                                'DataReturnFormat','cellarray');
                                               
    if ~isempty(marginDetails)
        isNaN = isnan([marginDetails{:,3}]');
        marginDetails(isNaN,3) = cellfun(@(x) [],marginDetails(isNaN,3),'UniformOutput',false); %replace NaN by empty
        marginDetails(datenum(marginDetails(:,1))~=valDate-1,:) = []; %keep the margin only from the previous day
    else
        marginDetails = cell(0,3);
    end
            
    logfile = logfile.msg('Determine %d margin values from %s.',size(marginDetails,1),conn.DataSource);
end