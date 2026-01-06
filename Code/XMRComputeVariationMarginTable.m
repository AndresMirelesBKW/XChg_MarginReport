function [vmFinal,mtmFinal] = XMRComputeVariationMarginTable(vmTmp)
%% XMRComputeVariationMarginTable computes the final variation margin table
%
% [vmFinal,mtmFinal] = XMRComputeVariationMarginTable(vmTmp)
%
% INPUT:
%   vmTmp (cell): initial margin table (before aggregation)
%   - vmTmp(:,1): valuation date
%   - vmTmp(:,2): SocGen account (e.g., BEEXP)
%   - vmTmp(:,3): currency (e.g., EUR)
%   - vmTmp(:,4): exchange (e.g., EEX)
%   - vmTmp(:,5): asset class (e.g., POWER)
%   - vmTmp(:,6): market area (e.g., Power Phelix Base) 
%   - vmTmp(:,7): variation margin
%   - vmTmp(:,8): MtM of open contracts
%OUTPUT:
%   imFinal (cell): initial margin table (final)
                                
    unMarket = unique(vmTmp(:,6)); %unique markets   
    
    vmFinal = cell(0,size(vmTmp,2)-1);
    mtmFinal = cell(0,size(vmTmp,2)-1);
    for mm=1:numel(unMarket)
        index = ismember(vmTmp(:,6),unMarket(mm)); %index of unique market
        vmFinal = [vmFinal;[vmTmp(find(index,1),1:6),sum([vmTmp{index,7}])]];
        mtmFinal = [mtmFinal;[vmTmp(find(index,1),1:6),sum([vmTmp{index,8}])]];
    end
    
    vmFinal([vmFinal{:,7}]'==0,:)=[]; %remove lines for which VM is zero
    mtmFinal([mtmFinal{:,7}]'==0,:)=[]; %remove lines for which MtM is zero    
end