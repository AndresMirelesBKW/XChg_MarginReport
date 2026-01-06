function [ECC,logfile] = XMRECC(balances,IMB,valDate,margin,config,logfile)
%% XMRECC extract ECC from balances until it is provided as seperate information form SocGen
%
% [ECC,logfile] = XMRECC(balances,ICETot,valDate,margin,config,logfile)
%
% INPUT:
%   balances (cell): initial margin table
%   - balances(:,1): valuation date
%   - balances(:,2): limit code (e.g., IM_EUR_CORPORATE)
%   - balances(:,3): limit name (e.g., Initial Margin Limit in EUR (Corporate))
%   - balances(:,4): limit category (LIQ)
%   - balances(:,5): limit unit (e.g., EUR)
%   - balances(:,6): current value
%   - balances(:,7): delta to the previous day
%   - balances(:,8): upper limit (from ALD)
%   - balances(:,9): lower limit (from ALD)
%   IMB (cell): initial margin table from breakdown
%   - IMB(:,1): valuation date
%   - IMB(:,2): valuation date
%   - IMB(:,3): currency
%   - IMB(:,4): exchange
%   - IMB(:,5): commodity - 'ALL'
%   - IMB(:,6:7): place holder
%   - IMB(:,8): total IM from ICE
%   logfile (FileLogger): logfile
%   valDate (double): valuation date (EoD date)
%   config (struct): configfile
%   conn (connection): DB connection
%   logfile (FileLogger): logfile
% OUTPUT:
%   ECC (cell): ICE initial margin table
%   - ECC(:,1): valuation date
%   - ECC(:,2): valuation date
%   - ECC(:,3): currency
%   - ECC(:,4): exchange - 'OTHER'
%   - ECC(:,5): commodity - 'ECC'
%   - ECC(:,6:7): place holder
%   - ECC(:,8): ECC - difference IM breakdown and balances
%   logfile (FileLogger): logfile
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    ECC = []; % initialise

    %% loop over currencies and calculate difference between IM breakdown and provided balances to extract the ECC 
    curr = unique(balances(:,5)); % unique currencies
    for c = 1:numel(curr) 
        indCurIMB = strcmpi(IMB(:,3), curr(c)); % index of IM win currency c in IMB
        indCurB = strcmpi(balances(:,5), curr(c)) & contains(balances(:,2),'CORPORATE') & ~contains(balances(:,2),'SPOT'); % index of IM win currency c in balances w/o spot
        indCurBSpot = strcmpi(balances(:,5), curr(c)) & contains(balances(:,2),'CORPORATE') & contains(balances(:,2),'SPOT'); % index of IM win currency c in balances - spot
       
        if any(indCurIMB) && any(indCurB) && any(indCurBSpot)
            IMBsum = sum(cell2mat(IMB(indCurIMB,8)));
            ECCtmp = balances{indCurB,6} - balances{indCurBSpot,6} - IMBsum; % ECC as Total - Spot - Sum from IMB

            % format output
            ECC = [ECC;[IMB(1,1), IMB(1,1), curr(c), {'ECC'}, {'ECC'}, {''}, {''}, num2cell(ECCtmp)]];
            
            logfile = logfile.succ('%s - ECC: %f %s', IMB{1,1}, ECCtmp, curr{c});   
        end
    end
end