// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../core/AccessControl.sol";
import "../core/ValidationRules.sol";

/**
 * @title CompanyRegistry
 * @notice Registry for Company management - Split from CarbonRegistryCore
 * @dev Implements QLDB company table (ledger.companyTable)
 */
contract CompanyRegistry is CarbonAccessControl, ValidationRules {
    
    // ============================================================================
    // STATE VARIABLES
    // ============================================================================
    
    /// @notice Mapping from companyId to Company struct
    mapping(uint256 => Company) private companies;
    
    /// @notice Mapping from taxId to companyId (for uniqueness check)
    mapping(string => uint256) private taxIdToCompanyId;
    
    /// @notice Mapping from email to companyId (for uniqueness check)
    mapping(string => uint256) private emailToCompanyId;
    
    /// @notice Secondary account balances for companies
    mapping(uint256 => mapping(string => uint256)) private companySecondaryBalances;
    
    /// @notice SLCF account balances for companies
    mapping(uint256 => mapping(string => uint256)) private companySLCFBalances;
    
    /// @notice Auto-incrementing company ID counter
    uint256 private nextCompanyId = 1;
    
    /// @notice Total number of companies
    uint256 public totalCompanies;
    
    // ============================================================================
    // EVENTS
    // ============================================================================
    
    event CompanyCreated(
        uint256 indexed companyId,
        string name,
        string taxId,
        CompanyRole companyRole,
        uint256 timestamp
    );
    
    event CompanyUpdated(
        uint256 indexed companyId,
        string field,
        uint256 timestamp
    );
    
    event CompanyStateChanged(
        uint256 indexed companyId,
        CompanyState oldState,
        CompanyState newState,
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
    
    constructor() CarbonAccessControl() {}
    
    // ============================================================================
    // COMPANY CRUD OPERATIONS
    // ============================================================================
    
    /**
     * @notice Create a new company
     * @dev Matches QLDB: company.service.ts create flow
     */
    function createCompany(
        string memory name,
        string memory taxId,
        string memory email,
        CompanyRole companyRole,
        string memory country
    ) external onlyDNA returns (uint256) {
        validateNonEmptyString(name);
        validateNonEmptyString(taxId);
        validateNonEmptyString(email);
        
        require(taxIdToCompanyId[taxId] == 0, "CompanyRegistry: TaxId exists");
        require(emailToCompanyId[email] == 0, "CompanyRegistry: Email exists");
        
        uint256 companyId = nextCompanyId++;
        
        Company storage company = companies[companyId];
        company.companyId = companyId;
        company.name = name;
        company.taxId = taxId;
        company.email = email;
        company.companyRole = companyRole;
        company.country = country;
        company.state = CompanyState.ACTIVE;
        company.createdTime = block.timestamp;
        
        if (companyRole == CompanyRole.PROJECT_DEVELOPER || 
            companyRole == CompanyRole.INDEPENDENT_CERTIFIER) {
            company.creditBalance = 0;
            company.programmeCount = 0;
        }
        
        taxIdToCompanyId[taxId] = companyId;
        emailToCompanyId[email] = companyId;
        totalCompanies++;
        
        emit CompanyCreated(companyId, name, taxId, companyRole, block.timestamp);
        
        return companyId;
    }
    
    /**
     * @notice Update company details
     */
    function updateCompanyDetails(
        uint256 companyId,
        string memory phoneNo,
        string memory website,
        string memory companyAddress,
        string memory logo
    ) external {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        require(
            canManageCompany(msg.sender, companyId) || hasRole(ROOT_ROLE, msg.sender),
            "CompanyRegistry: Not authorized"
        );
        
        Company storage company = companies[companyId];
        company.phoneNo = phoneNo;
        company.website = website;
        company.companyAddress = companyAddress;
        company.logo = logo;
        
        emit CompanyUpdated(companyId, "details", block.timestamp);
    }
    
    /**
     * @notice Suspend a company
     */
    function suspendCompany(uint256 companyId, string memory remarks) external onlyDNA {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        
        Company storage company = companies[companyId];
        CompanyState oldState = company.state;
        
        require(oldState == CompanyState.ACTIVE, "CompanyRegistry: Not active");
        
        company.state = CompanyState.SUSPENDED;
        company.remarks = remarks;
        
        emit CompanyStateChanged(companyId, oldState, CompanyState.SUSPENDED, block.timestamp);
    }
    
    /**
     * @notice Activate a company
     */
    function activateCompany(uint256 companyId) external onlyDNA {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        
        Company storage company = companies[companyId];
        CompanyState oldState = company.state;
        
        require(
            oldState == CompanyState.SUSPENDED || oldState == CompanyState.PENDING,
            "CompanyRegistry: Invalid state"
        );
        
        company.state = CompanyState.ACTIVE;
        
        emit CompanyStateChanged(companyId, oldState, CompanyState.ACTIVE, block.timestamp);
    }
    
    /**
     * @notice Update company credit balance
     */
    function updateCompanyBalance(
        uint256 companyId,
        uint256 newBalance,
        TxType txType
    ) external onlyAuthorizationRoles {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        
        Company storage company = companies[companyId];
        uint256 oldBalance = company.creditBalance;
        company.creditBalance = newBalance;
        company.creditTxTime = block.timestamp;
        company.lastUpdateVersion++;
        
        emit CompanyBalanceUpdated(companyId, oldBalance, newBalance, txType, block.timestamp);
    }
    
    /**
     * @notice Increment programme count for company
     */
    function incrementProgrammeCount(uint256 companyId) external onlyAuthorizationRoles {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        companies[companyId].programmeCount++;
    }
    
    // ============================================================================
    // VIEW FUNCTIONS
    // ============================================================================
    
    function getCompany(uint256 companyId) external view returns (Company memory) {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        return companies[companyId];
    }
    
    function getCompanyByTaxId(string memory taxId) external view returns (Company memory) {
        uint256 companyId = taxIdToCompanyId[taxId];
        require(companyId != 0, "CompanyRegistry: Not found");
        return companies[companyId];
    }
    
    function isCompanyActiveById(uint256 companyId) external view returns (bool) {
        return companies[companyId].companyId != 0 && 
               companies[companyId].state == CompanyState.ACTIVE;
    }
    
    function companyExists(uint256 companyId) external view returns (bool) {
        return companies[companyId].companyId != 0;
    }
    
    function getCompanyRole(uint256 companyId) external view returns (CompanyRole) {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        return companies[companyId].companyRole;
    }
    
    function getCompanyState(uint256 companyId) external view returns (CompanyState) {
        require(companies[companyId].companyId != 0, "CompanyRegistry: Not found");
        return companies[companyId].state;
    }
    
    function getCompanyIdsByRole(
        CompanyRole role,
        uint256 maxResults
    ) external view returns (uint256[] memory) {
        uint256[] memory result = new uint256[](maxResults);
        uint256 count = 0;
        
        for (uint256 i = 1; i < nextCompanyId && count < maxResults; i++) {
            if (companies[i].companyId != 0 && companies[i].companyRole == role) {
                result[count++] = i;
            }
        }
        
        uint256[] memory finalResult = new uint256[](count);
        for (uint256 i = 0; i < count; i++) {
            finalResult[i] = result[i];
        }
        
        return finalResult;
    }
    
    function getNextCompanyId() external view returns (uint256) {
        return nextCompanyId;
    }
}
