function [limitDetails,logfile] = XMRLoadLimitsAllegro(valDate,conn,logfile)
%% XMRLoadLimitsAllegro loads limit details from the Allegro DB 
%
% [limitDetails,logfile] = XMRLoadContractsAllegro(valDate,conn,logfile)
%
% INPUT:
%   valDate (double): valuation date (EoD date)
%   conn (connection): HZN connection 
%   logfile (FileLogger): logfile
% OUTPUT:
%   limitDetails (cell): limit details from Allegro
%   - limitDetail(:,1): limit code (e.g., IM_EUR_CORPORATE)
%   - limitDetail(:,2): limit description (e.g., Initial Margin Limit in EUR (Corporate))
%   - limitDetail(:,4): upper limit
%   - limitDetail(:,5): lower limit
%   logfile (FileLogger): logfile

    dateHZN = strcat('''',datestr(valDate,'dd.mm.yyyy'), '''');     
    formatHZN = strcat('''','dd.mm.yyyy', '''');       

    limitDetails = fetch(conn,['select F.bkw_keyfigure,F.bkw_keyfigure_desc,L.bkw_upperlimit,L.bkw_lowerlimit '... 
                                'from allegro.bkw_keyfigure F, allegro.bkw_keyfigurelimit L '...
                                'where F.bkw_keyfigure = L.bkw_keyfigure '...
                                'and L.bkw_valrangefrom <= to_date(',dateHZN,',',formatHZN,')'...
                                'and L.bkw_valrangeto >= to_date(',dateHZN,',',formatHZN,')'...
                                'and F.status = ''ACTIVE'''],'DataReturnFormat','cellarray');
                         
    for i=3:4 %3=upperlimit, 4=lowerlimit
        isNaN = isnan([limitDetails{:,i}]');
        limitDetails(isNaN,i) = cellfun(@(x) [],limitDetails(isNaN,i),'UniformOutput',false); %replace NaN by empty
    end                           

    logfile = logfile.msg('Determine %d active limits from %s',size(limitDetails,1),conn.DataSource);
 end