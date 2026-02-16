// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "./Types.sol";

/**
 * @title CarbonAccessControl
 * @notice Role-based access control for UNDP Carbon Registry
 * @dev Implements QLDB's access control patterns using OpenZeppelin AccessControl
 * 
 * Access Control Hierarchy (from QLDB):
 * - Root: System administrator (highest privilege)
 * - DNA: Designated National Authority (authorization, validation)
 * - Certifier: Independent Certifier (certification, validation)
 * - Developer: Project Developer (project creation, management)
 * - Ministry: Government ministry
 * - Manager: Organization manager
 * - ViewOnly: Read-only access
 * - API: External API access
 * 
 * Source: Verified against QLDB service access patterns
 * - casl/role.enum.ts
 * - enum/company.role.enum.ts
 * - Access checks in programme.service.ts, project-management.service.ts
 */
contract CarbonAccessControl is AccessControl, Types {
    
    // ============================================================================
    // ROLE DEFINITIONS - Matching QLDB Roles
    // ============================================================================
    
    /// @notice System root role (highest privilege)
    bytes32 public constant ROOT_ROLE = keccak256("ROOT_ROLE");
    
    /// @notice Designated National Authority role
    bytes32 public constant DNA_ROLE = keccak256("DNA_ROLE");
    
    /// @notice Independent Certifier role
    bytes32 public constant CERTIFIER_ROLE = keccak256("CERTIFIER_ROLE");
    
    /// @notice Project Developer role
    bytes32 public constant DEVELOPER_ROLE = keccak256("DEVELOPER_ROLE");
    
    /// @notice Ministry role
    bytes32 public constant MINISTRY_ROLE = keccak256("MINISTRY_ROLE");
    
    /// @notice Manager role (within organization)
    bytes32 public constant MANAGER_ROLE = keccak256("MANAGER_ROLE");
    
    /// @notice View only role (read-only access)
    bytes32 public constant VIEW_ONLY_ROLE = keccak256("VIEW_ONLY_ROLE");
    
    /// @notice API access role
    bytes32 public constant API_ROLE = keccak256("API_ROLE");
    
    /// @notice Climate Fund role
    bytes32 public constant CLIMATE_FUND_ROLE = keccak256("CLIMATE_FUND_ROLE");
    
    /// @notice Executive Committee role
    bytes32 public constant EXECUTIVE_COMMITTEE_ROLE = keccak256("EXECUTIVE_COMMITTEE_ROLE");
    
    // ============================================================================
    // STATE VARIABLES
    // ============================================================================
    
    /// @notice Mapping from address to company ID
    mapping(address => uint256) public addressToCompanyId;
    
    /// @notice Mapping from address to user role
    mapping(address => Role) public addressToUserRole;
    
    /// @notice Mapping from address to company role
    mapping(address => CompanyRole) public addressToCompanyRole;
    
    /// @notice Mapping to track if a company is active
    mapping(uint256 => bool) public isCompanyActive;
    
    /// @notice Mapping to track if an address is registered
    mapping(address => bool) public isAddressRegistered;
    
    // ============================================================================
    // EVENTS
    // ============================================================================
    
    event UserRegistered(
        address indexed userAddress,
        uint256 indexed companyId,
        Role userRole,
        CompanyRole companyRole
    );
    
    event UserRoleUpdated(
        address indexed userAddress,
        Role oldRole,
        Role newRole
    );
    
    event CompanyRoleUpdated(
        address indexed userAddress,
        CompanyRole oldRole,
        CompanyRole newRole
    );
    
    event CompanyStatusChanged(
        uint256 indexed companyId,
        bool isActive
    );
    
    // ============================================================================
    // CONSTRUCTOR
    // ============================================================================
    
    /**
     * @notice Initialize access control with root admin
     * @dev Deployer gets ROOT_ROLE and DEFAULT_ADMIN_ROLE
     */
    constructor() {
        // Grant root role to deployer
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(ROOT_ROLE, msg.sender);
        
        // Set role hierarchy: ROOT_ROLE is admin of all roles
        _setRoleAdmin(DNA_ROLE, ROOT_ROLE);
        _setRoleAdmin(CERTIFIER_ROLE, ROOT_ROLE);
        _setRoleAdmin(DEVELOPER_ROLE, ROOT_ROLE);
        _setRoleAdmin(MINISTRY_ROLE, ROOT_ROLE);
        _setRoleAdmin(MANAGER_ROLE, ROOT_ROLE);
        _setRoleAdmin(VIEW_ONLY_ROLE, ROOT_ROLE);
        _setRoleAdmin(API_ROLE, ROOT_ROLE);
        _setRoleAdmin(CLIMATE_FUND_ROLE, ROOT_ROLE);
        _setRoleAdmin(EXECUTIVE_COMMITTEE_ROLE, ROOT_ROLE);
    }
    
    // ============================================================================
    // USER REGISTRATION & MANAGEMENT
    // ============================================================================
    
    /**
     * @notice Register a new user with roles
     * @dev Can only be called by ROOT_ROLE or DNA_ROLE
     * @param userAddress Address of the user
     * @param companyId Company ID the user belongs to
     * @param userRole User's role (Root, Admin, Manager, ViewOnly)
     * @param companyRole Company's role (DNA, Certifier, Developer, etc.)
     */
    function registerUser(
        address userAddress,
        uint256 companyId,
        Role userRole,
        CompanyRole companyRole
    ) external {
        require(
            hasRole(ROOT_ROLE, msg.sender) || hasRole(DNA_ROLE, msg.sender),
            "CarbonAccessControl: Only ROOT or DNA can register users"
        );
        require(userAddress != address(0), "CarbonAccessControl: Zero address");
        require(!isAddressRegistered[userAddress], "CarbonAccessControl: Already registered");
        
        // Store user information
        addressToCompanyId[userAddress] = companyId;
        addressToUserRole[userAddress] = userRole;
        addressToCompanyRole[userAddress] = companyRole;
        isAddressRegistered[userAddress] = true;
        
        // Grant appropriate role based on company role
        bytes32 role = _companyRoleToBytes32(companyRole);
        _grantRole(role, userAddress);
        
        // If user is Admin or Manager, grant additional privileges
        if (userRole == Role.Admin || userRole == Role.Manager) {
            _grantRole(MANAGER_ROLE, userAddress);
        }
        
        // Mark company as active
        if (!isCompanyActive[companyId]) {
            isCompanyActive[companyId] = true;
        }
        
        emit UserRegistered(userAddress, companyId, userRole, companyRole);
    }
    
    /**
     * @notice Update user role
     * @param userAddress Address of the user
     * @param newRole New user role
     */
    function updateUserRole(
        address userAddress,
        Role newRole
    ) external onlyRole(ROOT_ROLE) {
        require(isAddressRegistered[userAddress], "CarbonAccessControl: User not registered");
        
        Role oldRole = addressToUserRole[userAddress];
        addressToUserRole[userAddress] = newRole;
        
        // Update manager role if needed
        if (newRole == Role.Admin || newRole == Role.Manager) {
            if (!hasRole(MANAGER_ROLE, userAddress)) {
                _grantRole(MANAGER_ROLE, userAddress);
            }
        } else {
            if (hasRole(MANAGER_ROLE, userAddress)) {
                _revokeRole(MANAGER_ROLE, userAddress);
            }
        }
        
        emit UserRoleUpdated(userAddress, oldRole, newRole);
    }
    
    /**
     * @notice Update company role
     * @param userAddress Address of the user
     * @param newCompanyRole New company role
     */
    function updateCompanyRole(
        address userAddress,
        CompanyRole newCompanyRole
    ) external onlyRole(ROOT_ROLE) {
        require(isAddressRegistered[userAddress], "CarbonAccessControl: User not registered");
        
        CompanyRole oldRole = addressToCompanyRole[userAddress];
        
        // Revoke old company role
        bytes32 oldRoleBytes = _companyRoleToBytes32(oldRole);
        _revokeRole(oldRoleBytes, userAddress);
        
        // Grant new company role
        bytes32 newRoleBytes = _companyRoleToBytes32(newCompanyRole);
        _grantRole(newRoleBytes, userAddress);
        
        addressToCompanyRole[userAddress] = newCompanyRole;
        
        emit CompanyRoleUpdated(userAddress, oldRole, newCompanyRole);
    }
    
    /**
     * @notice Set company active status
     * @param companyId Company ID
     * @param active Whether company is active
     */
    function setCompanyActive(
        uint256 companyId,
        bool active
    ) external onlyRole(ROOT_ROLE) {
        isCompanyActive[companyId] = active;
        emit CompanyStatusChanged(companyId, active);
    }
    
    // ============================================================================
    // ACCESS CONTROL MODIFIERS - QLDB Pattern Matching
    // ============================================================================
    
    /**
     * @notice Modifier: Only DNA role
     * @dev Matches QLDB pattern: companyRole === DNA
     */
    modifier onlyDNA() {
        require(
            hasRole(DNA_ROLE, msg.sender) || hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not DNA"
        );
        _;
    }
    
    /**
     * @notice Modifier: Only Certifier role
     * @dev Matches QLDB pattern: companyRole === INDEPENDENT_CERTIFIER
     */
    modifier onlyCertifier() {
        require(
            hasRole(CERTIFIER_ROLE, msg.sender) || hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Certifier"
        );
        _;
    }
    
    /**
     * @notice Modifier: Only Developer role
     * @dev Matches QLDB pattern: companyRole === PROJECT_DEVELOPER
     */
    modifier onlyDeveloper() {
        require(
            hasRole(DEVELOPER_ROLE, msg.sender) || hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Developer"
        );
        _;
    }
    
    /**
     * @notice Modifier: Only Climate Fund role
     * @dev Matches QLDB pattern: companyRole === CLIMATE_FUND (Sri Lanka Carbon Fund)
     */
    modifier onlyClimateFund() {
        require(
            hasRole(CLIMATE_FUND_ROLE, msg.sender) || hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Climate Fund"
        );
        _;
    }
    
    /**
     * @notice Modifier: Only Admin user role
     * @dev Matches QLDB pattern: role === Admin
     */
    modifier onlyAdmin() {
        require(
            addressToUserRole[msg.sender] == Role.Admin || 
            hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Admin"
        );
        _;
    }
    
    /**
     * @notice Modifier: Only Manager or Admin
     * @dev Matches QLDB pattern: role === Manager || role === Admin
     */
    modifier onlyManagerOrAdmin() {
        require(
            addressToUserRole[msg.sender] == Role.Admin ||
            addressToUserRole[msg.sender] == Role.Manager ||
            hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Manager or Admin"
        );
        _;
    }
    
    /**
     * @notice Modifier: Developer + Admin
     * @dev Matches QLDB pattern: companyRole === PROJECT_DEVELOPER && role === Admin
     */
    modifier onlyDeveloperAdmin() {
        require(
            (hasRole(DEVELOPER_ROLE, msg.sender) && 
             addressToUserRole[msg.sender] == Role.Admin) ||
            hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Developer Admin"
        );
        _;
    }
    
    /**
     * @notice Modifier: Certifier + Admin
     * @dev Matches QLDB pattern: companyRole === INDEPENDENT_CERTIFIER && role === Admin
     */
    modifier onlyCertifierAdmin() {
        require(
            (hasRole(CERTIFIER_ROLE, msg.sender) && 
             addressToUserRole[msg.sender] == Role.Admin) ||
            hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Certifier Admin"
        );
        _;
    }
    
    /**
     * @notice Modifier: Only company owner
     * @dev Matches QLDB pattern: companyId === user.companyId
     * @param companyId Company ID to check ownership
     */
    modifier onlyCompanyOwner(uint256 companyId) {
        require(
            addressToCompanyId[msg.sender] == companyId ||
            hasRole(ROOT_ROLE, msg.sender) ||
            hasRole(DNA_ROLE, msg.sender),
            "CarbonAccessControl: Not company owner"
        );
        _;
    }
    
    /**
     * @notice Modifier: Only if company is active
     * @param companyId Company ID to check
     */
    modifier onlyActiveCompany(uint256 companyId) {
        require(
            isCompanyActive[companyId],
            "CarbonAccessControl: Company is not active"
        );
        _;
    }
    
    /**
     * @notice Modifier: DNA or Ministry (authorization roles)
     * @dev Matches QLDB pattern for authorization actions
     */
    modifier onlyAuthorizationRoles() {
        require(
            hasRole(DNA_ROLE, msg.sender) ||
            hasRole(MINISTRY_ROLE, msg.sender) ||
            hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Not authorized for this action"
        );
        _;
    }
    
    /**
     * @notice Modifier: Executive Committee only
     * @dev For final validation approvals (Sri Lanka SLCF)
     */
    modifier onlyExecutiveCommittee() {
        require(
            hasRole(EXECUTIVE_COMMITTEE_ROLE, msg.sender) ||
            hasRole(ROOT_ROLE, msg.sender),
            "CarbonAccessControl: Caller is not Executive Committee"
        );
        _;
    }
    
    // ============================================================================
    // VIEW FUNCTIONS - Access Checks
    // ============================================================================
    
    /**
     * @notice Check if address is DNA
     */
    function isDNA(address account) public view returns (bool) {
        return hasRole(DNA_ROLE, account) || hasRole(ROOT_ROLE, account);
    }
    
    /**
     * @notice Check if address is Certifier
     */
    function isCertifier(address account) public view returns (bool) {
        return hasRole(CERTIFIER_ROLE, account) || hasRole(ROOT_ROLE, account);
    }
    
    /**
     * @notice Check if address is Developer
     */
    function isDeveloper(address account) public view returns (bool) {
        return hasRole(DEVELOPER_ROLE, account) || hasRole(ROOT_ROLE, account);
    }
    
    /**
     * @notice Check if address can manage company
     * @dev Matches QLDB pattern: Check if user is admin/manager of company
     */
    function canManageCompany(address account, uint256 companyId) public view returns (bool) {
        if (hasRole(ROOT_ROLE, account) || hasRole(DNA_ROLE, account)) {
            return true;
        }
        
        if (addressToCompanyId[account] != companyId) {
            return false;
        }
        
        Role userRole = addressToUserRole[account];
        return userRole == Role.Admin || userRole == Role.Manager;
    }
    
    /**
     * @notice Check if address can create programme
     * @dev Matches QLDB pattern: Developer + Admin/Manager
     */
    function canCreateProgramme(address account) public view returns (bool) {
        if (hasRole(ROOT_ROLE, account)) return true;
        
        if (!hasRole(DEVELOPER_ROLE, account)) return false;
        
        Role userRole = addressToUserRole[account];
        return userRole == Role.Admin || userRole == Role.Manager;
    }
    
    /**
     * @notice Check if address can certify
     * @dev Matches QLDB pattern: Certifier + Admin
     */
    function canCertify(address account) public view returns (bool) {
        if (hasRole(ROOT_ROLE, account)) return true;
        
        return hasRole(CERTIFIER_ROLE, account) && 
               addressToUserRole[account] == Role.Admin;
    }
    
    /**
     * @notice Check if address can authorize (final authorization)
     * @dev Matches QLDB pattern: DNA or Ministry
     */
    function canAuthorize(address account) public view returns (bool) {
        return hasRole(DNA_ROLE, account) || 
               hasRole(MINISTRY_ROLE, account) ||
               hasRole(ROOT_ROLE, account);
    }
    
    /**
     * @notice Check if certifier is assigned to project
     * @dev Matches QLDB pattern: independentCertifiers.includes(companyId)
     * @param account Address to check
     * @param certifierIds Array of assigned certifier company IDs
     */
    function isCertifierAssigned(
        address account,
        uint256[] memory certifierIds
    ) public view returns (bool) {
        if (!hasRole(CERTIFIER_ROLE, account)) return false;
        
        uint256 accountCompanyId = addressToCompanyId[account];
        
        for (uint256 i = 0; i < certifierIds.length; i++) {
            if (certifierIds[i] == accountCompanyId) {
                return true;
            }
        }
        
        return false;
    }
    
    /**
     * @notice Get user information
     * @param account Address to query
     */
    function getUserInfo(address account) 
        external 
        view 
        returns (
            uint256 companyId,
            Role userRole,
            CompanyRole companyRole,
            bool isRegistered
        ) 
    {
        return (
            addressToCompanyId[account],
            addressToUserRole[account],
            addressToCompanyRole[account],
            isAddressRegistered[account]
        );
    }
    
    // ============================================================================
    // INTERNAL HELPER FUNCTIONS
    // ============================================================================
    
    /**
     * @notice Convert CompanyRole enum to bytes32 role
     * @dev Maps company roles to contract roles
     */
    function _companyRoleToBytes32(CompanyRole companyRole) 
        internal 
        pure 
        returns (bytes32) 
    {
        if (companyRole == CompanyRole.DESIGNATED_NATIONAL_AUTHORITY) {
            return keccak256("DNA_ROLE");
        } else if (companyRole == CompanyRole.INDEPENDENT_CERTIFIER) {
            return keccak256("CERTIFIER_ROLE");
        } else if (companyRole == CompanyRole.PROJECT_DEVELOPER) {
            return keccak256("DEVELOPER_ROLE");
        } else if (companyRole == CompanyRole.MINISTRY) {
            return keccak256("MINISTRY_ROLE");
        } else if (companyRole == CompanyRole.API) {
            return keccak256("API_ROLE");
        } else if (companyRole == CompanyRole.CLIMATE_FUND) {
            return keccak256("CLIMATE_FUND_ROLE");
        } else if (companyRole == CompanyRole.EXECUTIVE_COMMITTEE) {
            return keccak256("EXECUTIVE_COMMITTEE_ROLE");
        } else {
            revert("CarbonAccessControl: Unknown company role");
        }
    }
}
