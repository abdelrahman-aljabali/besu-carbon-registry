// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Types.sol";

/**
 * @title ValidationRules
 * @notice Business validation rules for UNDP Carbon Registry
 * @dev All validation rules match QLDB business logic patterns
 * 
 * Validation Categories:
 * 1. Credit Balance & Amount Validations
 * 2. Stage & State Validations
 * 3. Ownership & Permission Validations
 * 4. Data Integrity Validations
 * 5. Business Rule Validations
 * 
 * Source: Verified against QLDB validation patterns
 * - programme.service.ts (balance, amount, percentage validations)
 * - programme-sl.service.ts (stage, ownership validations)
 * - credit-transactions-management.service.ts (transfer validations)
 * - Business Logic Data Models Analysis
 */
contract ValidationRules is Types {
    
    // ============================================================================
    // CONSTANTS - Validation Limits
    // ============================================================================
    
    /// @notice Minimum credit amount for transfers (1 credit with 18 decimals)
    uint256 public constant MIN_CREDIT_AMOUNT = 1 * 10**18;
    
    /// @notice Maximum credit amount per transaction (1 million credits)
    uint256 public constant MAX_CREDIT_AMOUNT = 1_000_000 * 10**18;
    
    /// @notice Minimum percentage value (0.01%)
    uint256 public constant MIN_PERCENTAGE = 1; // 0.01% (basis points)
    
    /// @notice Maximum percentage value (100%)
    uint256 public constant MAX_PERCENTAGE = 10000; // 100% (basis points)
    
    /// @notice Total percentage sum requirement (100%)
    uint256 public constant TOTAL_PERCENTAGE = 10000; // 100%
    
    /// @notice Minimum crediting period in years
    uint256 public constant MIN_CREDITING_PERIOD = 1;
    
    /// @notice Maximum crediting period in years
    uint256 public constant MAX_CREDITING_PERIOD = 50;
    
    // ============================================================================
    // ERROR DEFINITIONS - Custom Errors for Gas Efficiency
    // ============================================================================
    
    /// @notice Credit balance errors
    error InsufficientCreditBalance(uint256 available, uint256 required);
    error InvalidCreditAmount(uint256 amount);
    error CreditBalanceOverflow(uint256 balance);
    
    /// @notice Stage and state errors
    error InvalidProgrammeStage(ProgrammeStage current, ProgrammeStage required);
    error InvalidProjectStage(ProjectProposalStage current, ProjectProposalStage required);
    error CompanyNotActive(uint256 companyId);
    error ProgrammeNotAuthorized(string programmeId);
    
    /// @notice Ownership and permission errors
    error NotProgrammeOwner(uint256 companyId);
    error NotProjectOwner(uint256 companyId);
    error NotCertifierAssigned(uint256 companyId);
    error InvalidTaxId(string taxId);
    
    /// @notice Data integrity errors
    error InvalidPercentageSum(uint256 actual, uint256 expected);
    error InvalidArrayLength(uint256 length1, uint256 length2);
    error InvalidDateRange(uint256 startTime, uint256 endTime);
    error InvalidCreditingPeriod(uint256 period);
    error DuplicateEntry(string identifier);
    
    /// @notice Business rule errors
    error TransferToSelf(uint256 companyId);
    error RetirementNotAllowed(string reason);
    error FrozenCreditsCannotTransfer(uint256 amount);
    error InvalidCreditType(string expected, string actual);
    
    // ============================================================================
    // CREDIT BALANCE & AMOUNT VALIDATIONS
    // ============================================================================
    
    /**
     * @notice Validate sufficient credit balance
     * @dev Matches QLDB: if (creditBalance < amount) throw error
     * Source: programme.service.ts, line 717-719
     * @param available Available credit balance
     * @param required Required credit amount
     */
    function validateSufficientBalance(
        uint256 available,
        uint256 required
    ) internal pure {
        if (available < required) {
            revert InsufficientCreditBalance(available, required);
        }
    }
    
    /**
     * @notice Validate credit amount is positive and within limits
     * @dev Matches QLDB: amount must be > 0 and <= MAX_AMOUNT
     * @param amount Credit amount to validate
     */
    function validateCreditAmount(uint256 amount) internal pure {
        if (amount == 0 || amount < MIN_CREDIT_AMOUNT) {
            revert InvalidCreditAmount(amount);
        }
        if (amount > MAX_CREDIT_AMOUNT) {
            revert InvalidCreditAmount(amount);
        }
    }
    
    /**
     * @notice Validate credit balance doesn't overflow
     * @param balance Current balance
     * @param addition Amount to add
     */
    function validateBalanceAddition(
        uint256 balance,
        uint256 addition
    ) internal pure returns (uint256) {
        uint256 newBalance = balance + addition;
        if (newBalance < balance) {
            revert CreditBalanceOverflow(newBalance);
        }
        return newBalance;
    }
    
    /**
     * @notice Validate frozen credits don't prevent operation
     * @dev Matches QLDB: Check if credits are frozen before transfer
     * @param frozenAmount Amount of frozen credits
     * @param operationAmount Amount for operation
     */
    function validateNotFrozen(
        uint256 frozenAmount,
        uint256 operationAmount
    ) internal pure {
        if (frozenAmount >= operationAmount) {
            revert FrozenCreditsCannotTransfer(frozenAmount);
        }
    }
    
    // ============================================================================
    // STAGE & STATE VALIDATIONS
    // ============================================================================
    
    /**
     * @notice Validate programme is in required stage
     * @dev Matches QLDB: if (currentStage != AUTHORISED) throw error
     * Source: programme.service.ts, creditRetirement validations
     * @param current Current programme stage
     * @param required Required programme stage
     */
    function validateProgrammeStage(
        ProgrammeStage current,
        ProgrammeStage required
    ) internal pure {
        if (current != required) {
            revert InvalidProgrammeStage(current, required);
        }
    }
    
    /**
     * @notice Validate programme is authorized (for credit operations)
     * @dev Matches QLDB: programme.currentStage == AUTHORISED
     * @param stage Current programme stage
     */
    function validateProgrammeAuthorized(ProgrammeStage stage) internal pure {
        if (stage != ProgrammeStage.AUTHORISED) {
            revert InvalidProgrammeStage(stage, ProgrammeStage.AUTHORISED);
        }
    }
    
    /**
     * @notice Validate project is in required stage
     * @dev Matches QLDB: Stage-specific validations
     * Source: programme-sl.service.ts, stage transition checks
     * @param current Current project stage
     * @param required Required project stage
     */
    function validateProjectStage(
        ProjectProposalStage current,
        ProjectProposalStage required
    ) internal pure {
        if (current != required) {
            revert InvalidProjectStage(current, required);
        }
    }
    
    /**
     * @notice Validate project is authorized (final stage)
     * @dev Matches QLDB: projectProposalStage == AUTHORISED
     * @param stage Current project stage
     */
    function validateProjectAuthorized(ProjectProposalStage stage) internal pure {
        if (stage != ProjectProposalStage.AUTHORISED) {
            revert InvalidProjectStage(stage, ProjectProposalStage.AUTHORISED);
        }
    }
    
    /**
     * @notice Validate stage transition is allowed
     * @dev Matches QLDB: expectedCurrentProposalStages check
     * Source: programme-ledger.service.ts, line 357-429
     * @param current Current stage
     * @param allowedStages Array of allowed current stages for transition
     */
    function validateStageTransition(
        ProjectProposalStage current,
        ProjectProposalStage[] memory allowedStages
    ) internal pure returns (bool) {
        for (uint256 i = 0; i < allowedStages.length; i++) {
            if (current == allowedStages[i]) {
                return true;
            }
        }
        return false;
    }
    
    /**
     * @notice Validate company is active
     * @dev Matches QLDB: company.state == ACTIVE
     * @param state Company state
     * @param companyId Company ID (for error reporting)
     */
    function validateCompanyActive(
        CompanyState state,
        uint256 companyId
    ) internal pure {
        if (state != CompanyState.ACTIVE) {
            revert CompanyNotActive(companyId);
        }
    }
    
    // ============================================================================
    // OWNERSHIP & PERMISSION VALIDATIONS
    // ============================================================================
    
    /**
     * @notice Validate company owns the programme
     * @dev Matches QLDB: companyId check in programme ownership
     * @param programmeCompanyIds Array of company IDs that own the programme
     * @param companyId Company ID to check
     */
    function validateProgrammeOwnership(
        uint256[] memory programmeCompanyIds,
        uint256 companyId
    ) internal pure {
        for (uint256 i = 0; i < programmeCompanyIds.length; i++) {
            if (programmeCompanyIds[i] == companyId) {
                return; // Ownership confirmed
            }
        }
        revert NotProgrammeOwner(companyId);
    }
    
    /**
     * @notice Validate company owns the project
     * @dev Matches QLDB: project.companyId == user.companyId
     * @param projectCompanyId Project owner company ID
     * @param companyId Company ID to check
     */
    function validateProjectOwnership(
        uint256 projectCompanyId,
        uint256 companyId
    ) internal pure {
        if (projectCompanyId != companyId) {
            revert NotProjectOwner(companyId);
        }
    }
    
    /**
     * @notice Validate certifier is assigned to project
     * @dev Matches QLDB: independentCertifiers.includes(companyId)
     * Source: project-management.service.ts, line 163-165
     * @param certifierIds Array of assigned certifier IDs
     * @param companyId Certifier company ID to check
     */
    function validateCertifierAssignment(
        uint256[] memory certifierIds,
        uint256 companyId
    ) internal pure {
        for (uint256 i = 0; i < certifierIds.length; i++) {
            if (certifierIds[i] == companyId) {
                return; // Certifier is assigned
            }
        }
        revert NotCertifierAssigned(companyId);
    }
    
    /**
     * @notice Validate transfer is not to self
     * @dev Matches QLDB: fromCompanyId != toCompanyId
     * @param fromCompanyId Sender company ID
     * @param toCompanyId Receiver company ID
     */
    function validateNotTransferToSelf(
        uint256 fromCompanyId,
        uint256 toCompanyId
    ) internal pure {
        if (fromCompanyId == toCompanyId) {
            revert TransferToSelf(fromCompanyId);
        }
    }
    
    // ============================================================================
    // DATA INTEGRITY VALIDATIONS
    // ============================================================================
    
    /**
     * @notice Validate percentage sum equals 100%
     * @dev Matches QLDB: proponentPercentage.reduce((a,b) => a+b) == 100
     * Source: programme.service.ts, line 422-426
     * @param percentages Array of percentages (in basis points)
     */
    function validatePercentageSum(
        uint256[] memory percentages
    ) internal pure {
        uint256 sum = 0;
        for (uint256 i = 0; i < percentages.length; i++) {
            sum += percentages[i];
        }
        if (sum != TOTAL_PERCENTAGE) {
            revert InvalidPercentageSum(sum, TOTAL_PERCENTAGE);
        }
    }
    
    /**
     * @notice Validate percentage is within valid range
     * @dev Matches QLDB: percentage > 0
     * @param percentage Percentage value (in basis points)
     */
    function validatePercentage(uint256 percentage) internal pure {
        if (percentage == 0 || percentage > MAX_PERCENTAGE) {
            revert InvalidCreditAmount(percentage);
        }
    }
    
    /**
     * @notice Validate array lengths match
     * @dev Matches QLDB: proponentTaxVatId.length == proponentPercentage.length
     * Source: programme.service.ts, line 412-416
     * @param array1Length Length of first array
     * @param array2Length Length of second array
     */
    function validateArrayLengths(
        uint256 array1Length,
        uint256 array2Length
    ) internal pure {
        if (array1Length != array2Length) {
            revert InvalidArrayLength(array1Length, array2Length);
        }
    }
    
    /**
     * @notice Validate date range is valid
     * @dev Matches QLDB: startTime < endTime
     * Source: programme.service.ts, line 496-501
     * @param startTime Start timestamp
     * @param endTime End timestamp
     */
    function validateDateRange(
        uint256 startTime,
        uint256 endTime
    ) internal pure {
        if (startTime >= endTime) {
            revert InvalidDateRange(startTime, endTime);
        }
    }
    
    /**
     * @notice Validate date is in the future
     * @dev Matches QLDB: date > currentDate
     * Source: programme.service.ts, line 507-511
     * @param timestamp Timestamp to check
     */
    function validateFutureDate(uint256 timestamp) internal view {
        if (timestamp < block.timestamp) {
            revert InvalidDateRange(timestamp, block.timestamp);
        }
    }
    
    /**
     * @notice Validate crediting period is within limits
     * @dev Matches QLDB: Crediting period validation
     * @param periodYears Number of years
     */
    function validateCreditingPeriod(uint256 periodYears) internal pure {
        if (periodYears < MIN_CREDITING_PERIOD || periodYears > MAX_CREDITING_PERIOD) {
            revert InvalidCreditingPeriod(periodYears);
        }
    }
    
    /**
     * @notice Validate non-empty string
     * @param value String to validate
     */
    function validateNonEmptyString(string memory value) internal pure {
        if (bytes(value).length == 0) {
            revert InvalidTaxId(value);
        }
    }
    
    /**
     * @notice Validate array is not empty
     * @param length Array length
     */
    function validateNonEmptyArray(uint256 length) internal pure {
        if (length == 0) {
            revert InvalidArrayLength(length, 1);
        }
    }
    
    // ============================================================================
    // BUSINESS RULE VALIDATIONS
    // ============================================================================
    
    /**
     * @notice Validate credit retirement conditions
     * @dev Matches QLDB: Multiple retirement validations
     * Source: programme.service.ts, retirement logic
     * @param programmeStage Programme stage
     * @param creditBalance Available credits
     * @param retireAmount Amount to retire
     */
    function validateRetirement(
        ProgrammeStage programmeStage,
        uint256 creditBalance,
        uint256 retireAmount
    ) internal pure {
        // Must be authorized
        validateProgrammeAuthorized(programmeStage);
        
        // Must have sufficient balance
        validateSufficientBalance(creditBalance, retireAmount);
        
        // Amount must be valid
        validateCreditAmount(retireAmount);
    }
    
    /**
     * @notice Validate credit transfer conditions
     * @dev Matches QLDB: Transfer validation checks
     * Source: credit-transactions-management.service.ts
     * @param fromCompanyId Sender company ID
     * @param toCompanyId Receiver company ID
     * @param fromCompanyState Sender company state
     * @param toCompanyState Receiver company state
     * @param creditBalance Sender's credit balance
     * @param transferAmount Amount to transfer
     * @param frozenAmount Frozen credits amount
     */
    function validateTransfer(
        uint256 fromCompanyId,
        uint256 toCompanyId,
        CompanyState fromCompanyState,
        CompanyState toCompanyState,
        uint256 creditBalance,
        uint256 transferAmount,
        uint256 frozenAmount
    ) internal pure {
        // Cannot transfer to self
        validateNotTransferToSelf(fromCompanyId, toCompanyId);
        
        // Both companies must be active
        validateCompanyActive(fromCompanyState, fromCompanyId);
        validateCompanyActive(toCompanyState, toCompanyId);
        
        // Must have sufficient balance
        validateSufficientBalance(creditBalance, transferAmount);
        
        // Amount must be valid
        validateCreditAmount(transferAmount);
        
        // Cannot transfer frozen credits
        validateNotFrozen(frozenAmount, transferAmount);
    }
    
    /**
     * @notice Validate credit issuance conditions
     * @dev Matches QLDB: Issuance validation
     * @param projectStage Project stage
     * @param creditEst Estimated credits
     * @param creditIssued Already issued credits
     * @param issueAmount Amount to issue
     */
    function validateIssuance(
        ProjectProposalStage projectStage,
        uint256 creditEst,
        uint256 creditIssued,
        uint256 issueAmount
    ) internal pure {
        // Project must be authorized
        validateProjectAuthorized(projectStage);
        
        // Amount must be valid
        validateCreditAmount(issueAmount);
        
        // Cannot exceed estimated credits
        uint256 totalIssued = creditIssued + issueAmount;
        if (totalIssued > creditEst) {
            revert InsufficientCreditBalance(creditEst, totalIssued);
        }
    }
    
    /**
     * @notice Validate programme creation data
     * @dev Matches QLDB: Programme creation validations
     * @param startTime Programme start time
     * @param endTime Programme end time
     * @param creditingPeriod Crediting period in years
     * @param proponentCount Number of proponents
     * @param percentageCount Number of percentages
     */
    function validateProgrammeCreation(
        uint256 startTime,
        uint256 endTime,
        uint256 creditingPeriod,
        uint256 proponentCount,
        uint256 percentageCount
    ) internal pure {
        // Validate date range
        validateDateRange(startTime, endTime);
        
        // Validate crediting period
        validateCreditingPeriod(creditingPeriod);
        
        // Validate array lengths match
        validateArrayLengths(proponentCount, percentageCount);
        
        // At least one proponent
        validateNonEmptyArray(proponentCount);
    }
    
    /**
     * @notice Validate credit freeze conditions
     * @dev Matches QLDB: Freeze validation
     * @param creditBalance Available credits
     * @param freezeAmount Amount to freeze
     * @param alreadyFrozen Already frozen amount
     */
    function validateFreeze(
        uint256 creditBalance,
        uint256 freezeAmount,
        uint256 alreadyFrozen
    ) internal pure {
        // Amount must be valid
        validateCreditAmount(freezeAmount);
        
        // Must have sufficient unfrozen balance
        uint256 availableToFreeze = creditBalance - alreadyFrozen;
        validateSufficientBalance(availableToFreeze, freezeAmount);
    }
    
    /**
     * @notice Validate credit unfreeze conditions
     * @dev Matches QLDB: Unfreeze validation
     * @param frozenAmount Currently frozen amount
     * @param unfreezeAmount Amount to unfreeze
     */
    function validateUnfreeze(
        uint256 frozenAmount,
        uint256 unfreezeAmount
    ) internal pure {
        // Amount must be valid
        validateCreditAmount(unfreezeAmount);
        
        // Cannot unfreeze more than frozen
        validateSufficientBalance(frozenAmount, unfreezeAmount);
    }
    
    // ============================================================================
    // UTILITY FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Check if stage allows credit operations
     * @param stage Project or programme stage
     */
    function isStageAuthorized(ProjectProposalStage stage) internal pure returns (bool) {
        return stage == ProjectProposalStage.AUTHORISED || 
               stage == ProjectProposalStage.AUTHORIZED;
    }
    
    /**
     * @notice Calculate available credits (balance - frozen)
     * @param balance Total credit balance
     * @param frozen Frozen credits
     */
    function getAvailableCredits(
        uint256 balance,
        uint256 frozen
    ) internal pure returns (uint256) {
        if (frozen >= balance) {
            return 0;
        }
        return balance - frozen;
    }
    
    /**
     * @notice Validate multiple conditions at once
     * @dev Gas-efficient batch validation
     * @param conditions Array of boolean conditions
     */
    function validateAll(bool[] memory conditions) internal pure {
        for (uint256 i = 0; i < conditions.length; i++) {
            require(conditions[i], "Validation failed");
        }
    }
}
