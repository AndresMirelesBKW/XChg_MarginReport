function XChg_MarginReport(configfile,monitoringDate,gdmInst,hznInst)
%% XChg_MarginReport checks the SocGen files and reports the initial margin,
%% month variation margin and rolling variation margin utilisations
%
%[] = XChg_MarginReport(configfile,monitoringDate,gdmInst,hznInst)
%
%INPUT:
%   configfile (str): path of the configfile
%   monitoringDate (str): reporting date (EoD date + 1)
%   gdmInst (str): gdmInstances {P,Q,T,DEV}
%   hznInst (str): hznInstances {P,Q,T}
%COMMENT:
%   This code is tested and compatible with Matlab2015b & Matlab2019b
%  - mcc -m XChg_MarginReport
% VERSIONING:
% 2025-12a WESSC: workaround missing ICE IMB and ECC
% 2025-10a WESSC: new connection to snowflake-DB with password safe
% 2025-09a: bugfix and workaround ICE Power Options/Future exchange code issue
% 2025-02a: bugfix for sending emails
% 2024-05a: added check ImFinal != sum(Marginbreakdown)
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
    config.report.csv = fullfile(localPath,'Reports\');
    
    logfile = UtilFileLogger(config.log,DEBUG).open();
    
    monitoringDate = '11-Dec-2025';
    gdmInst = 'P';
    hznInst = 'P';
else
    DEBUG = false;
    config = UtilLoadXML(configfile);
    logfile = UtilFileLogger(config.log,DEBUG).open();
    
    [monitoringDate,logfile] = UtilReadCommandline(monitoringDate,logfile);
end

reportDate = datenum(monitoringDate); %report date is the day at which the code runs
valDate = reportDate-1; %valuation date is the previous day (i.e., the day with the EoD margin report)
startDate = datenum(dateshift(datetime(valDate,'ConvertFrom','datenum'),'start','year')); %first date of the current year

logfile = logfile.msg('EoD date: %s',datestr(valDate,'dd-mmm-yyyy'));
logfile = logfile.msg('Report date: %s',datestr(reportDate,'dd-mmm-yyyy'));

    try
        try
            configSrv = UtilLoadXML(config.server.path);

            %% set the correct paths to the SocGen files & the OP files
            config.trigger_margin.var.source.file = fullfile(configSrv.var.path,config.trigger_margin.var.source.file);
            config.report.path = configSrv.socgen.path;

            %% establish the HZN connection
            tstart = tic;
            instHZN = configSrv.hzn.(lower(hznInst));
            conn.hzn = database(instHZN.name,instHZN.user,instHZN.pwd,instHZN.driver,instHZN.conn);
            if conn.hzn.isopen
                logfile = logfile.succ('Connect to %s in in %0.3f sec',instHZN.name,round(toc(tstart),3));
            else
                ME = MException('ConnectToTargetDB:NoConnection','No connection to %s',instHZN.name);
                throw(ME);
            end

            %% establish the snowflake DB connection
            tstart = tic;
            targetDB = 'snowflake';
            [conn.(targetDB), logfile] = db_open_connection_snowflake(configSrv.(targetDB), logfile);
            if conn.(targetDB).isopen
                logfile = logfile.succ('Connect to %s in in %0.3f sec',configSrv.(targetDB).name,round(toc(tstart),3));
            else
                ME = MException('ConnectToTargetDB:NoConnection','No connection to %s',configSrv.(targetDB).name);
                throw(ME);
            end

            [limits,logfile] = XMRLoadLimitsAllegro(valDate,conn.hzn,logfile);
            [margin,logfile] = XMRLoadMarginDB(valDate,strsplit(config.report.currency,';'),config.initial_margin.limit_category,config.(targetDB),conn.(targetDB),logfile);
        catch ME
            logfile = logfile.err('%s - %s',ME.identifier,ME.message);
            logfile = UtilSendErrorNotification(['Exchange margin report: ',datestr(valDate)],ME,config.email.addresses,logfile);
            logfile = logfile.close();
            rethrow(ME);
        end

        %% IM report (DB) %%
        try
            logfile = logfile.msg('*** INITIAL MARGIN (DB) ***');
            [imFinal,logfile] = XMRInitialMarginBasic(valDate,startDate,limits,margin,config,logfile);
            logfile = XMRWriteMarginDB(imFinal,valDate,config.(targetDB),conn.(targetDB),logfile);
        catch ME
            logfile = logfile.err(ME.message);
            rethrow(ME);
        end

        %% IM detailed report (sorted by products) %%
        try
            logfile = logfile.msg('*** INITIAL MARGIN (DETAILED) ***');
            [imDetail,logfile] = XMRInitialMarginDetailed(valDate,reportDate,config,conn.hzn,logfile);
        catch ME
            if ~isa('imDetail','var'); imDetail = []; end
            logfile = logfile.err(ME.message);
        end

        %% IM spot report (sorted by currencies) %%
        try
            logfile = logfile.msg('*** INITIAL MARGIN (SPOT) ***');
            [imSpotDetail,logfile] = XMRInitialMarginSpot(valDate,reportDate,config,logfile);
        catch ME
            if ~isa('imSpotDetail','var'); imSpotDetail = []; end
            logfile = logfile.err(ME.message);
        end

        %% VM reports (DB) %%
        try
            logfile = logfile.msg('*** VARIATION MARGIN (DB) ***');
            [vmFinal,mtmFinal,logfile] = XMRVariationMargin(valDate,startDate,limits,margin,config,conn.hzn,logfile);
            logfile = XMRWriteMarginDB(vmFinal,valDate,config.(targetDB),conn.(targetDB),logfile);
            logfile = XMRWriteMarginDB(mtmFinal,valDate,config.(targetDB),conn.(targetDB),logfile);
        catch ME
            if ~isa('vmFinal','var'); vmFinal = []; end
            if ~isa('mtmFinal','var'); mtmFinal = []; end
            logfile = logfile.err(ME.message);
        end

        %% VM detailed report (sorted by products) %%
        try
            logfile = logfile.msg('*** VARIATION MARGIN (DETAILED) ***');
            [vmDetail,logfile] = XMRVariationMarginDetailed(valDate,reportDate,config,conn.hzn,logfile);
        catch ME
            if ~isa('vmDetail','var'); vmDetail = []; end
            logfile = logfile.err(ME.message);
        end

        %% VM spot report (sorted by products) %%
        try
            logfile = logfile.msg('*** VARIATION MARGIN (SPOT) ***');
            [vmSpotDetail,logfile] = XMRVariationMarginSpot(valDate,reportDate,config,conn.hzn,logfile);
        catch ME
            if ~isa('vmSpotDetail','var'); vmSpotDetail = []; end
            logfile = logfile.err(ME.message);
        end

        %         %% ICE IM from 07.11.2025 - Full IM from Nmargin-CSV %%
        %             try
        %                 logfile = logfile.msg('*** INITIAL MARGIN - ICE - NO BREAKDOWN (DB) ***');
        %                 [imICE,logfile] = XMRInitialMarginICE(valDate,startDate,limits,margin,config,conn,logfile);
        %             catch ME
        %                 logfile = logfile.err(ME.message);
        %             end
        %
        %             %% ECC - calculated from Balances until independent account is provided %%
        %             try
        %                 logfile = logfile.msg('*** ECC - FROM BALANCES (DB) ***');
        %                 [ECC,logfile] = XMRECC(imFinal,[imDetail;imICE],valDate,margin,config,logfile);
        %             catch ME
        %                 logfile = logfile.err(ME.message);
        %             end

        %% After 07.11.2025 use BKW_Balances for IM and ECC
        try
            if reportDate > datenum('07-11-2025' ,'dd-mm-yyyy')
                logfile = logfile.msg('*** INITIAL MARGIN from Balances after 06-11-25 ***');
                [imBalances,logfile] = XMRInitialMarginBalances(valDate,startDate,config,logfile);
            end
        catch ME
            if ~isa('imFinal', 'var'); vmSpotDetail = []; end
            logfile = logfile.err(ME.message);
        end

        %% Combine the detailed reports and write the margin breakdown to the DB
        try
            logfile = logfile.msg('*** MARGIN BREAKDOWN (DB) ***');
            if isempty([imDetail; imSpotDetail]) && isempty([vmDetail; vmSpotDetail])
                logfile = logfile.msg('No report on %s. Load latest report', datestr(valDate, 'dd-mm-yyyy'));
                logfile = XMRWriteBreakdownDB(valDate, config.(targetDB), conn.(targetDB), logfile);
            else
                if reportDate > datenum('07-11-2025' ,'dd-mm-yyyy')
                    logfile = XMRWriteBreakdownDB([imBalances;imSpotDetail], [vmDetail; vmSpotDetail], valDate, config.(targetDB), conn.(targetDB), logfile);
                else
                    logfile = XMRWriteBreakdownDB([imDetail;imSpotDetail],[vmDetail;vmSpotDetail],valDate,config.(targetDB),conn.(targetDB),logfile);
                end
            end
            
        catch ME
            logfile = logfile.err(ME.message);
        end

        %% VM trigger reports (month-to-date, rolling) %%
        try
            logfile = logfile.msg('*** VARIATION MARGIN TRIGGER (DB) ***');

            instGDM = configSrv.emx.(lower(gdmInst));
            server = {instGDM.url,instGDM.user,instGDM.pwd}; %structure that contains {GDM instance, username, password}
            logfile = logfile.msg('EMX server %s is: %s',gdmInst,server{1,1});

            [fx,logfile] = XMRExchangeRate(valDate,config,server,logfile);
            [mtmTrigger,logfile] = XMRVariationMarginTrigger(mtmFinal,valDate,margin,fx,config,logfile);
            logfile = XMRWriteMarginDB(mtmTrigger,valDate,config.(targetDB),conn.(targetDB),logfile);
            [vmTrigger,logfile] = XMRVariationMarginTrigger(vmFinal,valDate,margin,fx,config,logfile);
            logfile = XMRWriteMarginDB(vmTrigger,valDate,config.(targetDB),conn.(targetDB),logfile);
        catch ME
            logfile = logfile.err(ME.message);
        end

        %% Check balance in ImFinal is equal to sum imDetail %%
        try
            Balances = imFinal;
            ImBreakdown = [imDetail;imSpotDetail];
            %VmBreakdown = [vmDetail;vmSpotDetail];
            cur = {'EUR','USD','GBP'};
            check = ones(3,1);

            for i = 1:numel(cur)
                % find entries of currency i
                indBI = strcmp(Balances(:,5), cur{i}) & contains(Balances(:,2),'_MH');
                %indBV = strcmp(Balances(:,5), cur{i}) & contains(Balances(:,2),'CORPORATE') & contains(Balances(:,2),'CORPORATE');
                indI = strcmp(ImBreakdown(:,3), cur{i});
                %indV = strcmp(VmBreakdown(:,3), cur{i});

                SumBal = sum([Balances{indBI,6}]);
                SumIBD = sum([ImBreakdown{indI,8}]);

                if abs(SumBal-SumIBD) > 1000
                    check(i) = 0;
                end
            end

            if ~all(check)
                mailHeader = 'XChg_MarginReport: Consistency check failed';
                mailText   = [sprintf('\nThe initial margins in the following currencies failed the consistency checks on %s:\n',datestr(valDate)),sprintf('\n%s\n',cur{logical(~check)})];
                %% send the mail
                FROM = 'SRiskMarketsAnalytics@bkw.ch';
                SMTP = 'mailhost.bkw.ch';
                setpref('Internet', 'SMTP_Server', SMTP);
                setpref('Internet', 'E_mail', FROM);
                sendmail(strsplit(config.email.addresses,';'),mailHeader,mailText);
            end
        catch ME
            logfile = logfile.err(ME.message);
        end


        %% Send an error notification if certain files are not available yet %%
        try
            items = strcat({config.initial_margin.balance,config.initial_margin.margin,config.variation_margin.position,config.variation_margin.spot},datestr(valDate,'yyyymmdd'),'.csv');
            avl = false(size(items)); %available flag

            fileArchive = UtilFilesOnArchive(config.report.path,reportDate,today+1); %search BKW_Spot on the SocGenArchive
            for i=1:numel(fileArchive)
                if any(ismember(items,fileArchive(i).name))
                    avl(ismember(items,fileArchive(i).name)) = true;
                end
            end

            if ~all(avl) && ~ismember(weekday(valDate),[1,7])
                ME = MException('XChg_MarginReport:ReportingFilesNotAvailable',[sprintf('\nThe following SocGen reporting files are still missing:\n'),sprintf('%s\n',items{~avl})]);
                throw(ME);
            else
                logfile = logfile.close();
            end
        catch ME
            logfile = UtilSendErrorNotification(['Exchange margin report: ',datestr(valDate)],ME,config.email.addresses,logfile).close();
        end

    catch ME
        logfile = UtilSendErrorNotification(['Exchange margin report: ',datestr(valDate)],ME,config.email.addresses,logfile).close();
    end

end