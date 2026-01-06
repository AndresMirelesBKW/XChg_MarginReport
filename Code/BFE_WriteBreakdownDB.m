function logfile = BFE_WriteBreakdownDB(imDetail,vmDetail,valDate,configDB,conn,logfile)
%% BFE_WriteBreakdownDB writes the margin breakdown to the DB
%
% logfile = BFE_WriteBreakdownDB(margin,valDate,configDB,conn,logfile)
%
% INPUT:
%   im/vmDetail (cell): initial margin table
%   - im/vmDetail(:,1): valuation date
%   - im/vmDetail(:,2): delivery month
%   - im/vmDetail(:,3): currency 
%   - im/vmDetail(:,4): exchange 
%   - im/vmDetail(:,5): commodity
%   - im/vmDetail(:,6): market
%   - im/vmDetail(:,7): contract code
%   - im/vmDetail(:,8): initial/variation margin  
%   configDB (struct): configfile 
%   conn (connection): DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   logfile (FileLogger): logfile

    %% Generate the final breakdown cell array
    imComb = [];
    if ~isempty(imDetail); imComb = strcat(imDetail(:,7),imDetail(:,2)); end %combined code from contract code & delivery month
    vmComb = [];
    if ~isempty(vmDetail); vmComb = strcat(vmDetail(:,7),vmDetail(:,2)); end %combined code from contract code & delivery month

    breakdown = [imDetail,cell(size(imDetail,1),1)];
    for k=1:numel(vmComb)
        index = ismember(imComb,vmComb{k});
        if any(index)
            breakdown{index,9} = vmDetail{k,8}; %put the VM in the existing IM row
        else
            breakdown(end+1,:) = [vmDetail(k,1:7),cell(1,1),vmDetail(k,8)]; %generate a new VM row
        end  
    end        
    
    if isempty(breakdown)       
        logfile = logfile.err('No breakdown items.');
        return
    end
    
    %% Write to DB
    dateDB = strcat('''',datestr(valDate,'dd.mm.yyyy'), '''');
    formatDB = strcat('''','dd.mm.yyyy', '''');       
        
    breakdown(:,1) = cellstr(datestr(datenum(breakdown(:,1)),configDB.date_format)); %correct date_format 
    breakdown(:,2) = cellstr(datestr(datenum(breakdown(:,2)),configDB.date_format)); %correct date_format 
             
    tstart = tic;
    msgDB = exec(conn,['delete from ' configDB.breakdown ' B '...
            'where B.valuationdate = to_date(',dateDB,',',formatDB,')']); %delete value if present    
    try               
        logfile = logfile.msg('Delete %d rows from %s in %0.3f sec',msgDB.Statement.getUpdateCount,configDB.breakdown,round(toc(tstart),3));
    catch
        logfile = logfile.msg('No data deleted from %s',configDB.breakdown);        
    end                      
        
    tstart=tic;     
    nRows = size(breakdown,1);        
    colNames = {'VALUATIONDATE' 'DELIVERYMONTH' 'CURRENCY' 'EXCHANGE' 'COMMODITY' 'MARKET' 'CONTRACTCODE' 'INITIALMARGIN' 'VARIATIONMARGIN'}; %column names
    datainsert(conn,configDB.breakdown,colNames,breakdown); %insert the data into the DB
    logfile = logfile.succ('Insert %d breakdown items to %s in %0.3f sec',nRows,configDB.breakdown,round(toc(tstart),3));
end