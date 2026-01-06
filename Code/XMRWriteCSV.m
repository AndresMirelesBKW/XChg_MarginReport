function logfile = XMRWriteCSV(margin,valDate,path,columns,logfile)
%% XMRWriteCSV writes the margin breakdown csv file
% 
% logfile = XMRWriteCSV(margin,valDate,path,columns,logfile)
%
% INPUT:
%   margin (cell): margin table
%   - margin(:,1): valuation date
%   - margin(:,2): delivery month
%   - margin(:,3): currency 
%   - margin(:,4): exchange 
%   - margin(:,5): commodity
%   - margin(:,6): market
%   - margin(:,7): contract code
%   - margin(:,8): initial margin
%   valDate (str): CSV valuation date
%   path (str): CSV file name
%   columns (cell): column names 
%   logfile (FileLogger): logfile
% OUTPUT:
%   logfile (FileLogger): logfile

    csvPath= [path,valDate,'.csv'];
    try
        csvTable = cell2table(margin,'VariableNames',columns);
        writetable(csvTable,csvPath);
        logfile = logfile.msg('Write %s',csvPath);
    catch ME
        logfile = logfile.err('Could not write %s: %s',csvPath,ME.message);         
    end
        
end