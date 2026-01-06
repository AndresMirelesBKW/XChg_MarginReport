function Run_XChg_MarginReport()
    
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

    configfile = fullfile(localPath,'XChg_MarginReport_Config.xml'); 

    dates = datenum('24-Nov-2025', 'dd-mmm-yyyy'):datenum(today);
%     dates = datenum('13-Mar-2024', 'dd-mmm-yyyy'):datenum(today);
    
    gdmInst = 'P';
    hznInst = 'P'; 
    
    for d = dates
        XChg_MarginReport(configfile,datestr(d,'dd-mmm-yyyy'),gdmInst,hznInst);
    end
end