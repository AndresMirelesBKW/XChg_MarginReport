function logfile = XMRWriteMarginDB(marginFinal,valDate,configDB,conn,logfile)
%% XMRWriteMarginDB writes the current corporate limits to the DB
%
% logfile = XMRWriteMarginDB(margin,valDate,configDB,conn,logfile)
%
% INPUT:
%   marginFinal (cell): final margin table 
%   - marginFinal(:,1): valuation date
%   - marginFinal(:,2): limit code (e.g., IM_EUR_CORPORATE)
%   - marginFinal(:,3): limit name (e.g., Initial Margin Limit in EUR (Corporate))
%   - marginFinal(:,4): limit category (LIQ)
%   - marginFinal(:,5): limit unit (e.g., EUR)
%   - marginFinal(:,6): current value
%   - marginFinal(:,7): delta to the previous day
%   - marginFinal(:,8): upper limit (from ALD)
%   - marginFinal(:,9): lower limit (from ALD)
%   valDate (double): valuation date (EoD date)
%   configDB (struct): configfile 
%   conn (connection: DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   logfile (FileLogger): logfile

    dateDB = strcat('''',datestr(valDate,'dd.mm.yyyy'), '''');
    formatDB = strcat('''','dd.mm.yyyy', '''');       
 
    colNames = {'VALUATIONDATE' 'LIMIT_CODE' 'LIMIT_NAME' 'LIMIT_CATEGORY' 'LIMIT_UNIT' 'CURRENT_VALUE' 'DELTA_YESTERDAY' 'UPPER_LIMIT' 'LOWER_LIMIT'}; %column names
    marginFinal(:,1) = cellstr(datestr([marginFinal{:,1}],configDB.date_format)); %correct date_format 
        
    nRows = size(marginFinal,1);
    for i=1:nRows          
        limit_code = ['(',strcat('''',marginFinal{i,2},''''),')'];
            
        tstart = tic;            
        msgDB = exec(conn,['delete from ' configDB.limit ' L '...
                   'where L.valuationdate = to_date(',dateDB,',',formatDB,')'...
                   'and L.limit_code = ' limit_code]); %delete value if present
                   
        try               
            logfile = logfile.msg('Delete %d rows from %s for %s in %0.3f sec',msgDB.Statement.getUpdateCount,configDB.limit,marginFinal{i,2},round(toc(tstart),3));
        catch
            logfile = logfile.msg('No data deleted from %s for %s',configDB.limit,marginFinal{i,2});        
        end                       
    end
    
    tstart=tic;
    datainsert(conn,configDB.limit,colNames,marginFinal); %insert the data into the DB
    logfile = logfile.succ('Insert %d rows to %s in %0.3f sec',nRows,configDB.limit,round(toc(tstart),3));
end