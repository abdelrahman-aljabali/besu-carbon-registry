// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../core/AccessControl.sol";
import "../core/ValidationRules.sol";

/**
 * @title CreditManagement
 * @notice Manages credit operations: issuance, transfer, retirement, freeze/unfreeze
 * @dev Implements QLDB's 2 remaining tables: credit_blocks, overall
 * 
 * QLDB Tables Implemented:
 * - credit_blocks (ledger.creditBlocksTable) - Individual credit block tracking
 * - overall (ledger.overallTable) - Company balance aggregation
 * 
 * Operations Implemented:
 * - ISSUE (2) - Credit issuance
 * - TRANSFER (3) - Credit transfer
 * - RETIRE (5) - Credit retirement
 * - FREEZE (7) - Credit freezing
 * - UNFREEZE (9) - Credit unfreezing
 * - ISSUE_SL (31) - Sri Lanka credit issuance
 * - TRANSFER_SL (17) - Sri Lanka credit transfer
 * - RETIRE_SL (18) - Sri Lanka credit retirement
 * - CREDIT_BLOCK_SPLIT (40) - Credit block splitting
 * 
 * Source: Verified against QLDB service implementations
 * - programme-ledger.service.ts (transfer, freeze operations)
 * - credit-transactions-management.service.ts
 * - credit-blocks-management.service.ts
 */
contract CreditManagement is CarbonAccessControl, ValidationRules {
    
    // ============================================================================
    // STATE VARIABLES - Credit Blocks (credit_blocks table)
    // ============================================================================
    
    /// @notice Mapping from creditBlockId to CreditBlock struct
    mapping(string => CreditBlock) private creditBlocks;
    
    /// @notice Array of all credit block IDs
    string[] private creditBlockIds;
    
    /// @notice Check if credit block exists
    mapping(string => bool) private creditBlockExists;
    
    /// @notice Auto-incrementing credit block counter for ID generation
    uint256 private nextCreditBlockId = 1;
    
    /// @notice Total number of credit blocks
    uint256 public totalCreditBlocks;
    
    // ============================================================================
    // STATE VARIABLES - Company Balances (overall table)
    // ============================================================================
    
    /// @notice Company credit balance (companyId => balance)
    mapping(uint256 => uint256) public companyBalances;
    
    /// @notice Company frozen credit balance (companyId => frozenBalance)
    mapping(uint256 => uint256) public companyFrozenBalances;
    
    /// @notice Company secondary account balances (companyId => accountName => balance)
    mapping(uint256 => mapping(string => uint256)) public companySecondaryBalances;
    
    /// @notice Company SLCF account balances (companyId => accountName => balance)
    mapping(uint256 => mapping(string => uint256)) public companySLCFBalances;
    
    /// @notice Company last update version (companyId => version)
    mapping(uint256 => uint256) public companyLastUpdateVersion;
    
    /// @notice Company credit transaction time (companyId => timestamp)
    mapping(uint256 => uint256) public companyCreditTxTime;
    
    /// @notice Overall transaction records (for audit)
    mapping(string => CompanyBalance) private overallRecords;
    string[] private overallRecordIds;
    uint256 private nextOverallId = 1;
    
    // ============================================================================
    // STATE VARIABLES - Programme/Project Credit Tracking
    // ============================================================================
    
    /// @notice Programme credit balance (programmeId => balance)
    mapping(string => uint256) public programmeCreditBalance;
    
    /// @notice Programme credit issued (programmeId => issued)
    mapping(string => uint256) public programmeCreditIssued;
    
    /// @notice Programme credit frozen (programmeId => companyId => frozen)
    mapping(string => mapping(uint256 => uint256)) public programmeCreditFrozen;
    
    /// @notice Programme credit retired (programmeId => companyId => retired)
    mapping(string => mapping(uint256 => uint256)) public programmeCreditRetired;
    
    /// @notice Programme credit transferred (programmeId => companyId => transferred)
    mapping(string => mapping(uint256 => uint256)) public programmeCreditTransferred;
    
    /// @notice Project credit balance (refId => balance)
    mapping(string => uint256) public projectCreditBalance;
    
    /// @notice Project credit issued (refId => issued)
    mapping(string => uint256) public projectCreditIssued;
    
    /// @notice Project credit retired (refId => retired)
    mapping(string => uint256) public projectCreditRetired;
    
    /// @notice Project credit transferred (refId => transferred)
    mapping(string => uint256) public projectCreditTransferred;
    
    // ============================================================================
    // STATE VARIABLES - Sri Lanka (ProgrammeSL) Credit Tracking
    // ============================================================================
    
    /// @notice ProgrammeSL credit balance (programmeId => balance)
    mapping(string => uint256) public programmeSlCreditBalance;
    
    /// @notice ProgrammeSL credit issued (programmeId => issued)
    mapping(string => uint256) public programmeSlCreditIssued;
    
    /// @notice ProgrammeSL credit frozen (programmeId => frozen)
    mapping(string => uint256) public programmeSlCreditFrozen;
    
    /// @notice ProgrammeSL credit retired (programmeId => retired)
    mapping(string => uint256) public programmeSlCreditRetired;
    
    /// @notice ProgrammeSL credit transferred (programmeId => transferred)
    mapping(string => uint256) public programmeSlCreditTransferred;
    
    // ============================================================================
    // EVENTS - Credit Operations
    // ============================================================================
    
    event CreditIssued(
        string indexed programmeId,
        uint256 indexed companyId,
        uint256 amount,
        string serialNumber,
        TxType txType,
        uint256 timestamp
    );
    
    event CreditTransferred(
        string indexed programmeId,
        uint256 indexed fromCompanyId,
        uint256 indexed toCompanyId,
        uint256 amount,
        string txRef,
        uint256 timestamp
    );
    
    event CreditRetired(
        string indexed programmeId,
        uint256 indexed companyId,
        uint256 amount,
        string retirementReason,
        uint256 timestamp
    );
    
    event CreditFrozen(
        string indexed programmeId,
        uint256 indexed companyId,
        uint256 amount,
        string reason,
        uint256 timestamp
    );
    
    event CreditUnfrozen(
        string indexed programmeId,
        uint256 indexed companyId,
        uint256 amount,
        uint256 timestamp
    );
    
    event CreditBlockCreated(
        string indexed creditBlockId,
        string indexed projectRefId,
        uint256 indexed ownerCompanyId,
        uint256 creditAmount,
        string serialNumber,
        uint256 timestamp
    );
    
    event CreditBlockTransferred(
        string indexed creditBlockId,
        uint256 indexed fromCompanyId,
        uint256 indexed toCompanyId,
        uint256 amount,
        uint256 timestamp
    );
    
    event CreditBlockSplit(
        string indexed originalBlockId,
        string newBlockId1,
        string newBlockId2,
        uint256 amount1,
        uint256 amount2,
        uint256 timestamp
    );
    
    event CompanyBalanceUpdated(
        uint256 indexed companyId,
        uint256 oldBalance,
        uint256 newBalance,
        TxType txType,
        uint256 timestamp
    );
    
    // ============================================================================
    // CONSTRUCTOR
    // ============================================================================
    
    constructor() CarbonAccessControl() {
        // AccessControl constructor handles role setup
    }
    
    // ============================================================================
    // CREDIT ISSUANCE - Programme
    // ============================================================================
    
    /**
     * @notice Issue credits for an authorized programme
     * @dev Matches QLDB: TxType.ISSUE operation
     * Source: programme-ledger.service.ts credit issuance logic
     * @param programmeId Programme ID
     * @param companyId Company receiving credits
     * @param amount Credit amount to issue
     * @param serialNumber Serial number for the credits
     * @param creditEst Estimated total credits for validation
     */
    function issueCredit(
        string memory programmeId,
        uint256 companyId,
        uint256 amount,
        string memory serialNumber,
        uint256 creditEst
    ) external onlyDNA {
        // Validate amount
        validateCreditAmount(amount);
        
        // Validate not exceeding estimate
        uint256 alreadyIssued = programmeCreditIssued[programmeId];
        uint256 totalAfterIssue = alreadyIssued + amount;
        require(
            totalAfterIssue <= creditEst,
            "CreditManagement: Exceeds credit estimate"
        );
        
        // Update programme credits
        programmeCreditIssued[programmeId] = totalAfterIssue;
        programmeCreditBalance[programmeId] += amount;
        
        // Update company balance
        uint256 oldBalance = companyBalances[companyId];
        companyBalances[companyId] += amount;
        companyLastUpdateVersion[companyId]++;
        companyCreditTxTime[companyId] = block.timestamp;
        
        // Create credit block
        string memory creditBlockId = _generateCreditBlockId();
        _createCreditBlock(
            creditBlockId,
            programmeId,  // Using programmeId as projectRefId
            companyId,
            amount,
            serialNumber,
            "",  // vintage
            TxType.ISSUE
        );
        
        // Record overall transaction
        _recordOverallTransaction(companyId, amount, TxType.ISSUE, serialNumber);
        
        emit CreditIssued(programmeId, companyId, amount, serialNumber, TxType.ISSUE, block.timestamp);
        emit CompanyBalanceUpdated(companyId, oldBalance, companyBalances[companyId], TxType.ISSUE, block.timestamp);
    }
    
    /**
     * @notice Issue credits for a project (Project-based issuance)
     * @dev For project-based credit issuance
     * @param projectRefId Project reference ID
     * @param companyId Company receiving credits
     * @param amount Credit amount to issue
     * @param serialNumber Serial number
     * @param vintage Vintage year
     * @param creditEst Estimated total credits
     */
    function issueCreditForProject(
        string memory projectRefId,
        uint256 companyId,
        uint256 amount,
        string memory serialNumber,
        string memory vintage,
        uint256 creditEst
    ) external onlyDNA {
        // Validate amount
        validateCreditAmount(amount);
        
        // Validate not exceeding estimate
        uint256 alreadyIssued = projectCreditIssued[projectRefId];
        uint256 totalAfterIssue = alreadyIssued + amount;
        require(
            totalAfterIssue <= creditEst,
            "CreditManagement: Exceeds credit estimate"
        );
        
        // Update project credits
        projectCreditIssued[projectRefId] = totalAfterIssue;
        projectCreditBalance[projectRefId] += amount;
        
        // Update company balance
        uint256 oldBalance = companyBalances[companyId];
        companyBalances[companyId] += amount;
        companyLastUpdateVersion[companyId]++;
        companyCreditTxTime[companyId] = block.timestamp;
        
        // Create credit block
        string memory creditBlockId = _generateCreditBlockId();
        _createCreditBlock(
            creditBlockId,
            projectRefId,
            companyId,
            amount,
            serialNumber,
            vintage,
            TxType.ISSUE
        );
        
        // Record overall transaction
        _recordOverallTransaction(companyId, amount, TxType.ISSUE, serialNumber);
        
        emit CreditIssued(projectRefId, companyId, amount, serialNumber, TxType.ISSUE, block.timestamp);
        emit CompanyBalanceUpdated(companyId, oldBalance, companyBalances[companyId], TxType.ISSUE, block.timestamp);
    }
    
    /**
     * @notice Issue credits for Sri Lanka programme
     * @dev Matches QLDB: TxType.ISSUE_SL
     * @param programmeId ProgrammeSL ID
     * @param companyId Company receiving credits
     * @param amount Credit amount to issue
     * @param serialNumber Serial number
     * @param creditEst Estimated total credits
     */
    function issueCreditSl(
        string memory programmeId,
        uint256 companyId,
        uint256 amount,
        string memory serialNumber,
        uint256 creditEst
    ) external onlyDNA {
        // Validate amount
        validateCreditAmount(amount);
        
        // Validate not exceeding estimate
        uint256 alreadyIssued = programmeSlCreditIssued[programmeId];
        uint256 totalAfterIssue = alreadyIssued + amount;
        require(
            totalAfterIssue <= creditEst,
            "CreditManagement: Exceeds credit estimate"
        );
        
        // Update SL programme credits
        programmeSlCreditIssued[programmeId] = totalAfterIssue;
        programmeSlCreditBalance[programmeId] += amount;
        
        // Update company SLCF balance
        companySLCFBalances[companyId]["main"] += amount;
        companyLastUpdateVersion[companyId]++;
        companyCreditTxTime[companyId] = block.timestamp;
        
        // Create credit block
        string memory creditBlockId = _generateCreditBlockId();
        _createCreditBlock(
            creditBlockId,
            programmeId,
            companyId,
            amount,
            serialNumber,
            "",
            TxType.ISSUE_SL
        );
        
        emit CreditIssued(programmeId, companyId, amount, serialNumber, TxType.ISSUE_SL, block.timestamp);
    }
    
    // ============================================================================
    // CREDIT TRANSFER
    // ============================================================================
    
    /**
     * @notice Transfer credits between companies
     * @dev Matches QLDB: TxType.TRANSFER operation
     * Source: programme-ledger.service.ts transferProgramme
     * @param programmeId Programme ID
     * @param fromCompanyId Sender company ID
     * @param toCompanyId Receiver company ID
     * @param amount Credit amount to transfer
     * @param txRef Transaction reference
     */
    function transferCredit(
        string memory programmeId,
        uint256 fromCompanyId,
        uint256 toCompanyId,
        uint256 amount,
        string memory txRef
    ) external {
        // Validate sender is authorized
        require(
            addressToCompanyId[msg.sender] == fromCompanyId || 
            hasRole(ROOT_ROLE, msg.sender) ||
            hasRole(DNA_ROLE, msg.sender),
            "CreditManagement: Not authorized to transfer"
        );
        
        // Run transfer validation
        _validateTransfer(fromCompanyId, toCompanyId, amount);
        
        // Get available balance (balance - frozen)
        uint256 availableBalance = companyBalances[fromCompanyId] - companyFrozenBalances[fromCompanyId];
        validateSufficientBalance(availableBalance, amount);
        
        // Execute transfer
        uint256 oldFromBalance = companyBalances[fromCompanyId];
        uint256 oldToBalance = companyBalances[toCompanyId];
        
        companyBalances[fromCompanyId] -= amount;
        companyBalances[toCompanyId] += amount;
        
        // Update version and timestamp
        companyLastUpdateVersion[fromCompanyId]++;
        companyLastUpdateVersion[toCompanyId]++;
        companyCreditTxTime[fromCompanyId] = block.timestamp;
        companyCreditTxTime[toCompanyId] = block.timestamp;
        
        // Update programme tracking
        programmeCreditTransferred[programmeId][fromCompanyId] += amount;
        
        // Record overall transactions
        _recordOverallTransaction(fromCompanyId, amount, TxType.TRANSFER, txRef);
        _recordOverallTransaction(toCompanyId, amount, TxType.TRANSFER, txRef);
        
        emit CreditTransferred(programmeId, fromCompanyId, toCompanyId, amount, txRef, block.timestamp);
        emit CompanyBalanceUpdated(fromCompanyId, oldFromBalance, companyBalances[fromCompanyId], TxType.TRANSFER, block.timestamp);
        emit CompanyBalanceUpdated(toCompanyId, oldToBalance, companyBalances[toCompanyId], TxType.TRANSFER, block.timestamp);
    }
    
    /**
     * @notice Transfer credits (Sri Lanka)
     * @dev Matches QLDB: TxType.TRANSFER_SL
     */
    function transferCreditSl(
        string memory programmeId,
        uint256 fromCompanyId,
        uint256 toCompanyId,
        uint256 amount,
        string memory txRef
    ) external {
        // Validate sender is authorized
        require(
            addressToCompanyId[msg.sender] == fromCompanyId || 
            hasRole(ROOT_ROLE, msg.sender),
            "CreditManagement: Not authorized to transfer"
        );
        
        // Validate transfer
        _validateTransfer(fromCompanyId, toCompanyId, amount);
        
        // Check SL balance
        uint256 slBalance = companySLCFBalances[fromCompanyId]["main"];
        validateSufficientBalance(slBalance, amount);
        
        // Execute transfer
        companySLCFBalances[fromCompanyId]["main"] -= amount;
        companySLCFBalances[toCompanyId]["main"] += amount;
        
        // Update SL programme tracking
        programmeSlCreditTransferred[programmeId] += amount;
        
        emit CreditTransferred(programmeId, fromCompanyId, toCompanyId, amount, txRef, block.timestamp);
    }
    
    // ============================================================================
    // CREDIT RETIREMENT
    // ============================================================================
    
    /**
     * @notice Retire credits permanently
     * @dev Matches QLDB: TxType.RETIRE operation
     * Source: programme-ledger.service.ts retirement logic
     * @param programmeId Programme ID
     * @param companyId Company retiring credits
     * @param amount Credit amount to retire
     * @param retirementReason Reason for retirement
     */
    function retireCredit(
        string memory programmeId,
        uint256 companyId,
        uint256 amount,
        string memory retirementReason
    ) external {
        // Validate sender is authorized
        require(
            addressToCompanyId[msg.sender] == companyId || 
            hasRole(ROOT_ROLE, msg.sender) ||
            hasRole(DNA_ROLE, msg.sender),
            "CreditManagement: Not authorized to retire"
        );
        
        // Validate amount
        validateCreditAmount(amount);
        
        // Get available balance
        uint256 availableBalance = companyBalances[companyId] - companyFrozenBalances[companyId];
        validateSufficientBalance(availableBalance, amount);
        
        // Execute retirement
        uint256 oldBalance = companyBalances[companyId];
        companyBalances[companyId] -= amount;
        
        // Update programme tracking
        programmeCreditRetired[programmeId][companyId] += amount;
        programmeCreditBalance[programmeId] -= amount;
        
        // Update version and timestamp
        companyLastUpdateVersion[companyId]++;
        companyCreditTxTime[companyId] = block.timestamp;
        
        // Record overall transaction
        _recordOverallTransaction(companyId, amount, TxType.RETIRE, retirementReason);
        
        emit CreditRetired(programmeId, companyId, amount, retirementReason, block.timestamp);
        emit CompanyBalanceUpdated(companyId, oldBalance, companyBalances[companyId], TxType.RETIRE, block.timestamp);
    }
    
    /**
     * @notice Retire credits (Sri Lanka)
     * @dev Matches QLDB: TxType.RETIRE_SL
     */
    function retireCreditSl(
        string memory programmeId,
        uint256 companyId,
        uint256 amount,
        string memory retirementReason
    ) external {
        // Validate sender
        require(
            addressToCompanyId[msg.sender] == companyId || 
            hasRole(ROOT_ROLE, msg.sender),
            "CreditManagement: Not authorized to retire"
        );
        
        // Validate amount
        validateCreditAmount(amount);
        
        // Check SL balance
        uint256 slBalance = companySLCFBalances[companyId]["main"];
        uint256 slFrozen = programmeSlCreditFrozen[programmeId];
        uint256 availableSl = slBalance - slFrozen;
        validateSufficientBalance(availableSl, amount);
        
        // Execute retirement
        companySLCFBalances[companyId]["main"] -= amount;
        programmeSlCreditRetired[programmeId] += amount;
        programmeSlCreditBalance[programmeId] -= amount;
        
        emit CreditRetired(programmeId, companyId, amount, retirementReason, block.timestamp);
    }
    
    // ============================================================================
    // CREDIT FREEZE / UNFREEZE
    // ============================================================================
    
    /**
     * @notice Freeze credits for a company in a programme
     * @dev Matches QLDB: TxType.FREEZE operation
     * Source: programme-ledger.service.ts freezeProgramme
     * @param programmeId Programme ID
     * @param companyId Company ID
     * @param amount Amount to freeze
     * @param reason Freeze reason
     */
    function freezeCredit(
        string memory programmeId,
        uint256 companyId,
        uint256 amount,
        string memory reason
    ) external onlyDNA {
        // Validate amount
        validateCreditAmount(amount);
        
        // Get available balance (not already frozen)
        uint256 currentBalance = companyBalances[companyId];
        uint256 currentFrozen = companyFrozenBalances[companyId];
        uint256 availableToFreeze = currentBalance - currentFrozen;
        
        validateSufficientBalance(availableToFreeze, amount);
        
        // Execute freeze
        companyFrozenBalances[companyId] += amount;
        programmeCreditFrozen[programmeId][companyId] += amount;
        
        // Update version and timestamp
        companyLastUpdateVersion[companyId]++;
        companyCreditTxTime[companyId] = block.timestamp;
        
        // Record overall transaction
        _recordOverallTransaction(companyId, amount, TxType.FREEZE, reason);
        
        emit CreditFrozen(programmeId, companyId, amount, reason, block.timestamp);
    }
    
    /**
     * @notice Unfreeze previously frozen credits
     * @dev Matches QLDB: TxType.UNFREEZE operation
     * @param programmeId Programme ID
     * @param companyId Company ID
     * @param amount Amount to unfreeze
     */
    function unfreezeCredit(
        string memory programmeId,
        uint256 companyId,
        uint256 amount
    ) external onlyDNA {
        // Validate amount
        validateCreditAmount(amount);
        
        // Check sufficient frozen balance
        uint256 frozenBalance = companyFrozenBalances[companyId];
        validateSufficientBalance(frozenBalance, amount);
        
        // Check programme-specific frozen balance
        uint256 programmeFrozen = programmeCreditFrozen[programmeId][companyId];
        require(programmeFrozen >= amount, "CreditManagement: Insufficient programme frozen credits");
        
        // Execute unfreeze
        companyFrozenBalances[companyId] -= amount;
        programmeCreditFrozen[programmeId][companyId] -= amount;
        
        // Update version and timestamp
        companyLastUpdateVersion[companyId]++;
        companyCreditTxTime[companyId] = block.timestamp;
        
        // Record overall transaction
        _recordOverallTransaction(companyId, amount, TxType.UNFREEZE, "");
        
        emit CreditUnfrozen(programmeId, companyId, amount, block.timestamp);
    }
    
    /**
     * @notice Freeze all credits for a company (company suspension)
     * @dev Matches QLDB: freezeCompany in programme-ledger.service.ts
     * @param companyId Company ID to freeze
     * @param reason Freeze reason
     */
    function freezeCompanyCredits(
        uint256 companyId,
        string memory reason
    ) external onlyDNA {
        uint256 currentBalance = companyBalances[companyId];
        uint256 currentFrozen = companyFrozenBalances[companyId];
        uint256 toFreeze = currentBalance - currentFrozen;
        
        if (toFreeze > 0) {
            companyFrozenBalances[companyId] = currentBalance;
            companyLastUpdateVersion[companyId]++;
            companyCreditTxTime[companyId] = block.timestamp;
            
            _recordOverallTransaction(companyId, toFreeze, TxType.FREEZE, reason);
            
            emit CreditFrozen("", companyId, toFreeze, reason, block.timestamp);
        }
    }
    
    /**
     * @notice Unfreeze all credits for a company
     * @param companyId Company ID to unfreeze
     */
    function unfreezeCompanyCredits(uint256 companyId) external onlyDNA {
        uint256 frozenAmount = companyFrozenBalances[companyId];
        
        if (frozenAmount > 0) {
            companyFrozenBalances[companyId] = 0;
            companyLastUpdateVersion[companyId]++;
            companyCreditTxTime[companyId] = block.timestamp;
            
            _recordOverallTransaction(companyId, frozenAmount, TxType.UNFREEZE, "");
            
            emit CreditUnfrozen("", companyId, frozenAmount, block.timestamp);
        }
    }
    
    // ============================================================================
    // CREDIT BLOCK MANAGEMENT
    // ============================================================================
    
    /**
     * @notice Split a credit block into two blocks
     * @dev Matches QLDB: TxType.CREDIT_BLOCK_SPLIT
     * @param creditBlockId Original credit block ID
     * @param splitAmount Amount for first block (remainder goes to second)
     */
    function splitCreditBlock(
        string memory creditBlockId,
        uint256 splitAmount
    ) external {
        require(creditBlockExists[creditBlockId], "CreditManagement: Credit block not found");
        
        CreditBlock storage original = creditBlocks[creditBlockId];
        
        // Verify caller owns the credit block
        require(
            addressToCompanyId[msg.sender] == original.ownerCompanyId ||
            hasRole(ROOT_ROLE, msg.sender),
            "CreditManagement: Not credit block owner"
        );
        
        // Validate split amount
        require(splitAmount > 0 && splitAmount < original.creditAmount, "CreditManagement: Invalid split amount");
        
        uint256 remainingAmount = original.creditAmount - splitAmount;
        
        // Update original block with reduced amount
        original.creditAmount = splitAmount;
        original.txType = TxType.CREDIT_BLOCK_SPLIT;
        original.txTime = block.timestamp;
        
        // Create new block with remaining amount
        string memory newBlockId = _generateCreditBlockId();
        _createCreditBlock(
            newBlockId,
            original.projectRefId,
            original.ownerCompanyId,
            remainingAmount,
            original.serialNumber,
            original.vintage,
            TxType.CREDIT_BLOCK_SPLIT
        );
        
        emit CreditBlockSplit(creditBlockId, creditBlockId, newBlockId, splitAmount, remainingAmount, block.timestamp);
    }
    
    /**
     * @notice Transfer a credit block to another company
     * @dev Updates credit block ownership
     * @param creditBlockId Credit block ID
     * @param toCompanyId Receiving company ID
     */
    function transferCreditBlock(
        string memory creditBlockId,
        uint256 toCompanyId
    ) external {
        require(creditBlockExists[creditBlockId], "CreditManagement: Credit block not found");
        
        CreditBlock storage creditBlock = creditBlocks[creditBlockId];
        uint256 fromCompanyId = creditBlock.ownerCompanyId;
        
        // Verify caller owns the credit block
        require(
            addressToCompanyId[msg.sender] == fromCompanyId ||
            hasRole(ROOT_ROLE, msg.sender),
            "CreditManagement: Not credit block owner"
        );
        
        // Cannot transfer to self
        require(fromCompanyId != toCompanyId, "CreditManagement: Cannot transfer to self");
        
        // Update ownership
        creditBlock.previousOwnerCompanyId = fromCompanyId;
        creditBlock.ownerCompanyId = toCompanyId;
        creditBlock.isNotTransferred = false;
        creditBlock.txType = TxType.TRANSFER;
        creditBlock.txTime = block.timestamp;
        
        emit CreditBlockTransferred(creditBlockId, fromCompanyId, toCompanyId, creditBlock.creditAmount, block.timestamp);
    }
    
    /**
     * @notice Get credit block by ID
     * @param creditBlockId Credit block ID
     * @return CreditBlock struct
     */
    function getCreditBlock(string memory creditBlockId) external view returns (CreditBlock memory) {
        require(creditBlockExists[creditBlockId], "CreditManagement: Credit block not found");
        return creditBlocks[creditBlockId];
    }
    
    /**
     * @notice Get all credit blocks owned by a company
     * @param companyId Company ID
     * @param maxResults Maximum results
     * @return Array of credit block IDs
     */
    function getCreditBlocksByOwner(
        uint256 companyId,
        uint256 maxResults
    ) external view returns (string[] memory) {
        string[] memory result = new string[](maxResults);
        uint256 count = 0;
        
        for (uint256 i = 0; i < creditBlockIds.length && count < maxResults; i++) {
            if (creditBlocks[creditBlockIds[i]].ownerCompanyId == companyId) {
                result[count] = creditBlockIds[i];
                count++;
            }
        }
        
        // Resize array
        string[] memory finalResult = new string[](count);
        for (uint256 i = 0; i < count; i++) {
            finalResult[i] = result[i];
        }
        
        return finalResult;
    }
    
    // ============================================================================
    // VIEW FUNCTIONS - Balances
    // ============================================================================
    
    /**
     * @notice Get company total credit balance
     * @param companyId Company ID
     * @return Total balance
     */
    function getCompanyBalance(uint256 companyId) external view returns (uint256) {
        return companyBalances[companyId];
    }
    
    /**
     * @notice Get company available balance (total - frozen)
     * @param companyId Company ID
     * @return Available balance
     */
    function getCompanyAvailableBalance(uint256 companyId) external view returns (uint256) {
        uint256 total = companyBalances[companyId];
        uint256 frozen = companyFrozenBalances[companyId];
        return total > frozen ? total - frozen : 0;
    }
    
    /**
     * @notice Get company frozen balance
     * @param companyId Company ID
     * @return Frozen balance
     */
    function getCompanyFrozenBalance(uint256 companyId) external view returns (uint256) {
        return companyFrozenBalances[companyId];
    }
    
    /**
     * @notice Get company SLCF balance
     * @param companyId Company ID
     * @param accountName Account name (e.g., "main")
     * @return SLCF balance
     */
    function getCompanySLCFBalance(
        uint256 companyId,
        string memory accountName
    ) external view returns (uint256) {
        return companySLCFBalances[companyId][accountName];
    }
    
    /**
     * @notice Get programme credit info
     * @param programmeId Programme ID
     * @return balance Current balance
     * @return issued Total issued
     */
    function getProgrammeCreditInfo(string memory programmeId) 
        external 
        view 
        returns (uint256 balance, uint256 issued) 
    {
        return (
            programmeCreditBalance[programmeId],
            programmeCreditIssued[programmeId]
        );
    }
    
    /**
     * @notice Get project credit info
     * @param projectRefId Project reference ID
     * @return balance Current balance
     * @return issued Total issued
     * @return retired Total retired
     * @return transferred Total transferred
     */
    function getProjectCreditInfo(string memory projectRefId) 
        external 
        view 
        returns (
            uint256 balance,
            uint256 issued,
            uint256 retired,
            uint256 transferred
        ) 
    {
        return (
            projectCreditBalance[projectRefId],
            projectCreditIssued[projectRefId],
            projectCreditRetired[projectRefId],
            projectCreditTransferred[projectRefId]
        );
    }
    
    /**
     * @notice Get programme SL credit info
     * @param programmeId Programme ID
     */
    function getProgrammeSlCreditInfo(string memory programmeId) 
        external 
        view 
        returns (
            uint256 balance,
            uint256 issued,
            uint256 frozen,
            uint256 retired,
            uint256 transferred
        ) 
    {
        return (
            programmeSlCreditBalance[programmeId],
            programmeSlCreditIssued[programmeId],
            programmeSlCreditFrozen[programmeId],
            programmeSlCreditRetired[programmeId],
            programmeSlCreditTransferred[programmeId]
        );
    }
    
    // ============================================================================
    // INTERNAL HELPER FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Validate transfer parameters
     */
    function _validateTransfer(
        uint256 fromCompanyId,
        uint256 toCompanyId,
        uint256 amount
    ) internal pure {
        // Cannot transfer to self
        require(fromCompanyId != toCompanyId, "CreditManagement: Cannot transfer to self");
        
        // Amount must be valid
        require(amount > 0, "CreditManagement: Amount must be positive");
    }
    
    /**
     * @notice Generate unique credit block ID
     */
    function _generateCreditBlockId() internal returns (string memory) {
        uint256 id = nextCreditBlockId++;
        return string(abi.encodePacked("CB-", _uint256ToString(id), "-", _uint256ToString(block.timestamp)));
    }
    
    /**
     * @notice Create a new credit block
     */
    function _createCreditBlock(
        string memory creditBlockId,
        string memory projectRefId,
        uint256 ownerCompanyId,
        uint256 creditAmount,
        string memory serialNumber,
        string memory vintage,
        TxType txType
    ) internal {
        CreditBlock storage newBlock = creditBlocks[creditBlockId];
        newBlock.creditBlockId = creditBlockId;
        newBlock.projectRefId = projectRefId;
        newBlock.ownerCompanyId = ownerCompanyId;
        newBlock.creditAmount = creditAmount;
        newBlock.serialNumber = serialNumber;
        newBlock.vintage = vintage;
        newBlock.txType = txType;
        newBlock.txTime = block.timestamp;
        newBlock.createTime = block.timestamp;
        newBlock.isNotTransferred = true;
        newBlock.reservedCreditAmount = 0;
        newBlock.txRef = "";
        
        creditBlockExists[creditBlockId] = true;
        creditBlockIds.push(creditBlockId);
        totalCreditBlocks++;
        
        emit CreditBlockCreated(creditBlockId, projectRefId, ownerCompanyId, creditAmount, serialNumber, block.timestamp);
    }
    
    /**
     * @notice Record overall transaction for audit trail
     */
    function _recordOverallTransaction(
        uint256 companyId,
        uint256 amount,
        TxType txType,
        string memory /* txRef */
    ) internal {
        string memory txId = string(abi.encodePacked("OV-", _uint256ToString(nextOverallId++)));
        
        CompanyBalance storage record = overallRecords[txId];
        record.txId = txId;
        record.companyId = companyId;
        record.txType = txType;
        record.txTime = block.timestamp;
        record.creditBalance = companyBalances[companyId];
        record.creditChange = amount;
        record.lastUpdateVersion = companyLastUpdateVersion[companyId];
        record.programmeCount = 0; // Not tracked per transaction
        record.creditTxTime = block.timestamp;
        
        overallRecordIds.push(txId);
    }
    
    /**
     * @notice Convert uint256 to string
     */
    function _uint256ToString(uint256 value) internal pure returns (string memory) {
        if (value == 0) {
            return "0";
        }
        uint256 temp = value;
        uint256 digits;
        while (temp != 0) {
            digits++;
            temp /= 10;
        }
        bytes memory buffer = new bytes(digits);
        while (value != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + uint256(value % 10)));
            value /= 10;
        }
        return string(buffer);
    }
    
    // ============================================================================
    // ADMIN FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Set company balance directly (for migration/emergency)
     * @dev Only ROOT can use this
     * @param companyId Company ID
     * @param balance New balance
     */
    function setCompanyBalance(
        uint256 companyId,
        uint256 balance
    ) external onlyRole(ROOT_ROLE) {
        uint256 oldBalance = companyBalances[companyId];
        companyBalances[companyId] = balance;
        companyLastUpdateVersion[companyId]++;
        
        emit CompanyBalanceUpdated(companyId, oldBalance, balance, TxType.CREATE, block.timestamp);
    }
    
    /**
     * @notice Get all credit block IDs (paginated)
     * @param offset Start index
     * @param limit Maximum results
     */
    function getCreditBlockIds(
        uint256 offset,
        uint256 limit
    ) external view returns (string[] memory) {
        uint256 totalCount = creditBlockIds.length;
        
        if (offset >= totalCount) {
            return new string[](0);
        }
        
        uint256 end = offset + limit;
        if (end > totalCount) {
            end = totalCount;
        }
        
        uint256 resultCount = end - offset;
        string[] memory result = new string[](resultCount);
        
        for (uint256 i = 0; i < resultCount; i++) {
            result[i] = creditBlockIds[offset + i];
        }
        
        return result;
    }
}
