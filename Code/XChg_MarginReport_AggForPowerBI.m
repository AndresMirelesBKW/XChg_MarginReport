function XChg_MarginReport_AggForPowerBI(configfile)
%% XChg_MarginReport_AggForPowerBI aggregates the daily IM/VM-CSV files to generate the PowerBI output
%
% [] = XChg_MarginReport_AggForPowerBI(configfile)
%
% INPUT:
%   configfile (str): path of the configfile
% COMMENT:
%   - This code is tested/compiled with Matlab2019b
%   - mcc -m XChg_MarginReport_AggForPowerBI
% VERSIONING:
% 2024-05a: added email notification on error
% 20XX-XXa: original version
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    if ~isdeployed
        HMMmatlabPath = '\\main\apl\AppleBox\27_SvnWESSC\03_MatlabTools';
        localPath = '\\main\apl\AppleBox\27_SvnWESSC\06_srv04976_Applikationen_EH\XChg_MarginReport\';
        ff = dir(HMMmatlabPath);
        path(path,HMMmatlabPath)
        for i = 1:length(ff)
            if ff(i).isdir && ~strcmp(ff(i).name,'.') && ~strcmp(ff(i).name,'..')
                if ff(i).name(1)=='+'
                    import([ff(i).name,'.*']);
                else
                    path(path,[HMMmatlabPath,'\',ff(i).name])
                end
            end
        end   
        DEBUG = true;

        configfile = fullfile(localPath,'XChg_MarginReport_Config.xml');   
        config = UtilLoadXML(configfile);
        config.powerbi.uploadpath = fullfile(localPath,'PowerBI\MarginBreakup.csv');       
    else
        DEBUG = false;      
        config  = UtilLoadXML(configfile);      
    end
    
    try
        startDate = datenum(dateshift(datetime(now,'ConvertFrom','datenum'),'start','year',1-config.powerbi.history));

        %% Determine report file from report archive 
        for j=1:numel(config.powerbi.margin)   
            fileArchive{j} = UtilFilesOnArchive(config.powerbi.dailypath,startDate,now); %search SocGen_IM files on the the report archive
            for i=size(fileArchive{j},1):-1:1           
                if ~any([strfind(fileArchive{j}(i).name,config.powerbi.margin{j}.futfile),strfind(fileArchive{j}(i).name,config.powerbi.margin{j}.spotfile)]) || datenum(fileArchive{j}(i).name(end-11:end-4),'yyyymmdd') <= startDate
                    fileArchive{j}(i,:)=[];
                else
                    fileArchive{j}(i).valdate= datenum(fileArchive{j}(i).name(end-11:end-4),'yyyymmdd');
                end    
            end  
        end

        uniqueDates = unique([[fileArchive{1}.valdate],[fileArchive{2}.valdate]]); %unique dates
        outputHead = {'ValuationDate','Currency','Exchange','Commodity','Market','DeliveryMonth','ContractCode','OptionType','OptionStrike','NetContracts',config.powerbi.margin{1}.type,config.powerbi.margin{2}.type};
        output = [];  
        for i=1:numel(uniqueDates)  

            input = cell(numel(config.powerbi.margin),1);
            combinedCode = cell(numel(config.powerbi.margin),1);
            for j=1:numel(config.powerbi.margin)        
                indexDate = [fileArchive{j}.valdate]==uniqueDates(i);
                indexDate = find(indexDate);

                for n=1:numel(indexDate)           
                    inputTmp = table2cell(readtable(fullfile(fileArchive{j}(indexDate(n)).folder,fileArchive{j}(indexDate(n)).name),'ReadVariableNames',true,'Format','%D %q %q %q %q %q %q %q %f %f %f'));
                    combinedCodeTmp = strcat(inputTmp(:,3),inputTmp(:,7),inputTmp(:,6),inputTmp(:,8),num2str([inputTmp{:,9}]'));
                    for k=1:size(inputTmp,1)
                        for m=1:size(inputTmp,2)
                            try
                                if any(isnan(inputTmp{k,m})) || isempty(inputTmp{k,m}); inputTmp{k,m}=''; end
                            catch
                                if any(isnat(inputTmp{k,m})) || isempty(inputTmp{k,m}); inputTmp{k,m}=''; end
                            end   
                        end
                    end     
                    input{j} = [input{j};inputTmp];
                    combinedCode{j} = [combinedCode{j};combinedCodeTmp];
                end
            end

            outputTmp = [input{1},cell(size(input{1},1),1)];
            for k=1:numel(combinedCode{2})
                index = ismember(combinedCode{1},combinedCode{2}{k});
                if any(index)
                    outputTmp{index,12} = input{2}{k,11};
                else
                    outputTmp(end+1,:) = [input{2}(k,1:10),cell(1,1),input{2}(k,11)];
                    combinedCode{1}{end+1} = combinedCode{2}{k};
                end  
            end        
            output = [output;outputTmp];        
        end
        output = cell2table(output,'VariableNames',outputHead); %sort by optimization region
        output = sortrows(output,{'Commodity','Market','DeliveryMonth','ContractCode','ValuationDate'});        
        writetable(output,config.powerbi.uploadpath);      
    
    catch ME
        UtilSendErrorNotification(['Exchange margin report Aggregation for Power BI: ',datestr(today)],ME,config.email.addresses);
    end
end