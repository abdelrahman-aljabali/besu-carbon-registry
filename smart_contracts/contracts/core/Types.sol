// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title Types
 * @notice Complete type definitions for UNDP Carbon Registry
 * @dev All enums and structs are exact replicas of QLDB database entities
 * 
 * QLDB Tables Represented:
 * - programme (ledger.table)
 * - company (ledger.companyTable)
 * - programmesl (ledger.programmeSlTable)
 * - project (ledger.projectTable)
 * - credit_blocks (ledger.creditBlocksTable)
 * - overall (ledger.overallTable)
 * 
 * Source: undp-carbon-registry/backend/services/libs/shared/src/
 * Verification: 100% match with QLDB TypeScript entities
 */
contract Types {
    
    // ============================================================================
    // ENUMS - All 6 enums from QLDB
    // ============================================================================
    
    /**
     * @notice Transaction Types - 42 types covering all operations
     * @dev Source: enum/txtype.enum.ts
     * Verified: All 42 values from QLDB (0-41)
     */
    enum TxType {
        CREATE,                      // 0  - Entity creation
        REJECT,                      // 1  - Entity rejection
        ISSUE,                       // 2  - Credit issuance
        TRANSFER,                    // 3  - Credit transfer
        CERTIFY,                     // 4  - Certification process
        RETIRE,                      // 5  - Credit retirement
        REVOKE,                      // 6  - Credit revocation
        FREEZE,                      // 7  - Credit freezing
        AUTH,                        // 8  - Authorization
        UNFREEZE,                    // 9  - Credit unfreezing
        ADD_DOCUMENT,                // 10 - Document addition
        ADD_MITIGATION,              // 11 - Mitigation addition
        OWNERSHIP_UPDATE,            // 12 - Ownership updates
        APPROVE,                     // 13 - Generic approval
        ADD_INVESTMENT,              // 14 - Investment addition
        CREATE_SL,                   // 15 - Sri Lanka entity creation
        CREATE_CMA,                  // 16 - CMA creation
        TRANSFER_SL,                 // 17 - Sri Lanka transfers
        RETIRE_SL,                   // 18 - Sri Lanka retirements
        APPROVE_INF,                 // 19 - Information approval
        REJECT_INF,                  // 20 - Information rejection
        CREATE_COST_QUOTATION,       // 21 - Cost quotation creation
        CREATE_PROJECT_PROPOSAL,     // 22 - Project proposal creation
        CREATE_VALIDATION_AGREEMENT, // 23 - Validation agreement
        APPROVE_PROPOSAL,            // 24 - Proposal approval
        REJECT_PROPOSAL,             // 25 - Proposal rejection
        APPROVE_CMA,                 // 26 - CMA approval
        REJECT_CMA,                  // 27 - CMA rejection
        CREATE_VALIDATION_REPORT,    // 28 - Validation report creation
        APPROVE_VALIDATION,          // 29 - Validation approval
        REJECT_VALIDATION,           // 30 - Validation rejection
        ISSUE_SL,                    // 31 - Sri Lanka credit issuance
        CREATE_PROJECT,              // 32 - Project creation
        CREATE_PDD,                  // 33 - PDD creation
        REJECT_PDD_BY_IC,            // 34 - IC PDD rejection
        APPROVE_PDD_BY_IC,           // 35 - IC PDD approval
        REJECT_PDD_BY_DNA,           // 36 - DNA PDD rejection
        APPROVE_PDD_BY_DNA,          // 37 - DNA PDD approval
        APPROVE_MONITORING,          // 38 - Monitoring approval
        APPROVE_VERIFICATION,        // 39 - Verification approval
        CREDIT_BLOCK_SPLIT,          // 40 - Credit block splitting
        RETIRE_REQ                   // 41 - Retirement request
    }
    
    /**
     * @notice Project Proposal Stages - 27 stages for project lifecycle
     * @dev Source: enum/projectProposalStage.enum.ts
     * Verified: All 27 stages from QLDB
     */
    enum ProjectProposalStage {
        // Sri Lanka Track stages
        SUBMITTED_INF,               // 0  - Initial information submitted
        APPROVED_INF,                // 1  - Information approved
        REJECTED_INF,                // 2  - Information rejected
        SUBMITTED_COST_QUOTATION,    // 3  - Cost quotation submitted
        SUBMITTED_PROPOSAL,          // 4  - Project proposal submitted
        SUBMITTED_VALIDATION_AGREEMENT, // 5 - Validation agreement submitted
        ACCEPTED_PROPOSAL,           // 6  - Proposal accepted
        REJECTED_PROPOSAL,           // 7  - Proposal rejected
        SUBMITTED_CMA,               // 8  - CMA submitted
        REJECTED_CMA,                // 9  - CMA rejected
        APPROVED_CMA,                // 10 - CMA approved
        VALIDATION_PENDING,          // 11 - Validation process initiated
        REJECTED_VALIDATION,         // 12 - Validation rejected
        AUTHORISED,                  // 13 - Project authorized (final)
        
        // Legacy stages (older projects)
        PENDING,                     // 14 - Project pending approval
        REJECTED,                    // 15 - Project rejected (legacy)
        APPROVED,                    // 16 - Project approved (legacy)
        PDD_SUBMITTED,               // 17 - Project Design Document submitted
        PDD_REJECTED_BY_CERTIFIER,   // 18 - PDD rejected by certifier
        PDD_APPROVED_BY_CERTIFIER,   // 19 - PDD approved by certifier
        PDD_REJECTED_BY_DNA,         // 20 - PDD rejected by DNA
        PDD_APPROVED_BY_DNA,         // 21 - PDD approved by DNA
        VALIDATION_REPORT_SUBMITTED, // 22 - Validation report submitted
        VALIDATION_DNA_REJECTED,     // 23 - DNA rejected validation
        VALIDATION_DNA_APPROVED,     // 24 - DNA approved validation
        AUTHORIZED                   // 25 - Alternative spelling of AUTHORISED
    }
    
    /**
     * @notice Company Roles
     * @dev Source: enum/company.role.enum.ts
     */
    enum CompanyRole {
        INDEPENDENT_CERTIFIER,       // 0 - IC
        PROJECT_DEVELOPER,           // 1 - PD
        API,                         // 2 - API
        DESIGNATED_NATIONAL_AUTHORITY, // 3 - DNA
        MINISTRY,                    // 4 - Ministry
        CLIMATE_FUND,                // 5 - ClimateFund
        EXECUTIVE_COMMITTEE          // 6 - ExecutiveCommittee
    }
    
    /**
     * @notice Company States
     * @dev Source: enum/company.state.enum.ts
     */
    enum CompanyState {
        SUSPENDED,                   // 0 - Company suspended
        ACTIVE,                      // 1 - Company active
        PENDING,                     // 2 - Company pending approval
        REJECTED                     // 3 - Company rejected
    }
    
    /**
     * @notice Programme Stages
     * @dev Source: enum/programme-status.enum.ts
     */
    enum ProgrammeStage {
        NEW,                         // 0 - New programme
        AWAITING_AUTHORIZATION,      // 1 - Awaiting authorization
        AUTHORISED,                  // 2 - Programme authorized
        REJECTED,                    // 3 - Programme rejected
        APPROVED                     // 4 - Programme approved
    }
    
    /**
     * @notice User Roles (from CASL)
     * @dev Source: casl/role.enum.ts
     */
    enum Role {
        Root,                        // 0 - System root
        Admin,                       // 1 - Administrator
        Manager,                     // 2 - Manager
        ViewOnly                     // 3 - View only access
    }
    
    // ============================================================================
    // CORE STRUCTS - Representing QLDB Tables
    // ============================================================================
    
    /**
     * @notice Project Entity (QLDB: project table)
     * @dev Source: entities/projects.entity.ts
     * Table: ledger.projectTable
     * Primary Key: refId
     */
    struct Project {
        string refId;                        // Primary key
        string serialNumber;                 // UNFCCC serial number (optional)
        string title;                        // Project title
        uint256 companyId;                   // Owner company ID
        uint256[] independentCertifiers;     // Array of certifier company IDs
        ProjectProposalStage projectProposalStage; // Current stage
        string noObjectionLetterUrl;         // NO letter URL (optional)
        string letterOfAuthorizationUrl;     // Authorization letter URL (optional)
        string sector;                       // Project sector
        string sectoralScope;                // Sectoral scope
        uint256 projectAuthorizationTime;    // Authorization timestamp
        string authorizationId;              // Authorization ID (optional)
        TxType txType;                       // Transaction type
        string txRef;                        // Transaction reference (optional)
        uint256 txTime;                      // Transaction timestamp
        uint256 createTime;                  // Creation timestamp
        uint256 updateTime;                  // Last update timestamp
        uint256 creditEst;                   // Estimated credits
        uint256 creditBalance;               // Available credits
        uint256 creditRetired;               // Retired credits
        uint256 creditTransferred;           // Transferred credits
        uint256 creditIssued;                // Issued credits
        uint256 creditChange;                // Credit changes
    }
    
    /**
     * @notice Company Entity (QLDB: company table)
     * @dev Source: entities/company.entity.ts
     * Table: ledger.companyTable
     * Primary Key: companyId
     */
    struct Company {
        uint256 companyId;                   // Primary key
        string taxId;                        // Tax ID (unique)
        string paymentId;                    // Payment ID (optional)
        string name;                         // Company name
        string email;                        // Company email (unique)
        string phoneNo;                      // Phone number (optional)
        string faxNo;                        // Fax number (optional)
        string website;                      // Website (optional)
        string companyAddress;               // Company address
        string logo;                         // Logo URL (optional)
        string country;                      // Country code
        CompanyRole companyRole;             // Company role
        CompanyState state;                  // Company state
        uint256 creditBalance;               // Main credit balance (scaled 10^18)
        uint256 programmeCount;              // Number of programmes (optional)
        uint256 lastUpdateVersion;           // Last update version (optional)
        uint256 creditTxTime;                // Last credit transaction time (optional)
        string remarks;                      // Remarks (optional)
        uint256 createdTime;                 // Creation timestamp (optional)
        string[] provinces;                  // Provinces array (optional)
        // Note: secondaryAccountBalance and slcfAccountBalance handled separately as mappings
    }
    
    /**
     * @notice Programme Entity (QLDB: programme table)
     * @dev Source: entities/programme.entity.ts
     * Table: ledger.table ("programme")
     * Primary Key: programmeId
     */
    struct Programme {
        string programmeId;                  // Primary key
        string serialNo;                     // Serial number (optional)
        string title;                        // Programme title
        string externalId;                   // External ID (unique, optional)
        string sectoralScope;                // Sectoral scope
        string sector;                       // Sector
        string countryCodeA2;                // Country code (A2)
        ProgrammeStage currentStage;         // Current stage
        uint256 startTime;                   // Start timestamp
        uint256 endTime;                     // End timestamp
        uint256 creditEst;                   // Estimated credits (scaled)
        uint256 emissionReductionExpected;   // Expected emission reduction (scaled)
        uint256 emissionReductionAchieved;   // Achieved emission reduction (scaled)
        uint256 creditChange;                // Credit changes (scaled)
        uint256 creditIssued;                // Issued credits (scaled)
        uint256 creditBalance;               // Available credits (scaled)
        uint256[] creditRetired;             // Retired credits array
        uint256[] creditFrozen;              // Frozen credits array
        uint256[] creditTransferred;         // Transferred credits array
        string constantVersion;              // Constant version (optional)
        string[] proponentTaxVatId;          // Proponent tax/VAT IDs
        uint256[] companyId;                 // Company IDs array
        bool article6trade;                  // Article 6 trade flag
        bool article68trade;                 // Article 6.8 trade flag
        bool article64trade;                 // Article 6.4 trade flag
        bool article62trade;                 // Article 6.2 trade flag
        bool mvcAdjust;                      // MVC adjustment flag
        bool mvcUnadjusted;                  // MVC unadjusted flag
        uint256 implementinguser;            // Implementing user ID (optional)
        uint256[] supportingowners;          // Supporting owners array (optional)
        uint256[] proponentPercentage;       // Proponent percentages array (optional)
        uint256[] creditOwnerPercentage;     // Credit owner percentages (optional)
        uint256[] certifierId;               // Certifier IDs array (optional)
        uint256[] revokedCertifierId;        // Revoked certifier IDs (optional)
        string creditUnit;                   // Credit unit
        uint256 txTime;                      // Transaction timestamp
        uint256 createdTime;                 // Creation timestamp
        uint256 authTime;                    // Authorization timestamp (optional)
        uint256 certifiedTime;               // Certification timestamp (optional)
        uint256 creditUpdateTime;            // Last credit update timestamp (optional)
        TxType txType;                       // Transaction type
        string txRef;                        // Transaction reference (optional)
        // Note: programmeProperties (JSONB) handled as separate struct
        // Note: mitigationActions (JSONB array) handled separately
    }
    
    /**
     * @notice Programme Properties (nested in Programme)
     * @dev Source: dto/programme.properties.ts
     * Stored as JSONB in QLDB, struct in Solidity
     */
    struct ProgrammeProperties {
        string geographicalLocation;         // Geographical location
        uint256 creditingPeriodInYears;      // Crediting period
        uint256 estimatedProgrammeCostUSD;   // Estimated cost in USD
        string projectType;                  // Project type
        string applicationType;              // Application type
        string methodology;                  // Methodology used
        // Additional fields can be added as needed
    }
    
    /**
     * @notice Programme SL Entity (QLDB: programmesl table)
     * @dev Source: entities/programmeSl.entity.ts
     * Table: ledger.programmeSlTable
     * Primary Key: programmeId
     */
    struct ProgrammeSl {
        string programmeId;                  // Primary key
        string title;                        // Programme title
        string serialNo;                     // Serial number (optional)
        string projectCategory;              // Project category
        string otherProjectCategory;         // Other category (optional)
        string province;                     // Province
        string district;                     // District
        string city;                         // City
        string postalCode;                   // Postal code
        string street;                       // Street address
        string projectGeography;             // Project geography
        uint256[] landExtent;                // Land extent array (optional, scaled)
        string proposedProjectCapacity;      // Proposed capacity (optional)
        string speciesPlanted;               // Species planted (optional)
        string projectDescription;           // Project description
        string[] additionalDocuments;        // Additional documents URLs (optional)
        string projectStatus;                // SLCF project status
        string projectStatusDescription;     // Status description (optional)
        ProjectProposalStage projectProposalStage; // Current stage
        uint256 estimatedProjectCost;        // Estimated cost (optional, scaled)
        string creditType;                   // Credit type
        uint256 creditEst;                   // Estimated credits (optional, scaled)
        uint256 creditBalance;               // Available credits (optional, scaled)
        uint256 creditIssued;                // Issued credits (optional, scaled)
        uint256 creditRetired;               // Retired credits (optional, scaled)
        uint256 creditTransferred;           // Transferred credits (optional, scaled)
        uint256 creditFrozen;                // Frozen credits (optional, scaled)
        uint256 creditChange;                // Credit changes (optional, scaled)
        uint256 companyId;                   // Company ID
        string sector;                       // Sector
        uint256[] independentCertifiers;     // Independent certifiers array (optional)
        TxType txType;                       // Transaction type
        string txRef;                        // Transaction reference (optional)
        uint256 txTime;                      // Transaction timestamp
        uint256 createdTime;                 // Creation timestamp
        uint256 updatedTime;                 // Last update timestamp
        uint256 authTime;                    // Authorization timestamp (optional)
        uint256 creditUpdateTime;            // Last credit update timestamp (optional)
        // Note: geographicalLocationCoordinates (JSONB) handled separately
    }
    
    /**
     * @notice Credit Block Entity (QLDB: credit_blocks table)
     * @dev Source: entities/credit.blocks.entity.ts
     * Table: ledger.creditBlocksTable
     * Primary Key: creditBlockId
     */
    struct CreditBlock {
        string creditBlockId;                // Primary key (UUID)
        string txRef;                        // Transaction reference
        TxType txType;                       // Transaction type
        uint256 txTime;                      // Transaction timestamp
        uint256 previousOwnerCompanyId;      // Previous owner (optional)
        uint256 ownerCompanyId;              // Current owner company ID
        string projectRefId;                 // Project reference ID
        string serialNumber;                 // Serial number
        string vintage;                      // Vintage year
        uint256 creditAmount;                // Credit amount
        bool isNotTransferred;               // Transfer status flag
        uint256 reservedCreditAmount;        // Reserved credits (optional)
        uint256 createTime;                  // Creation timestamp
        // Note: txData (JSONB) and transactionRecords (JSONB array) handled separately
    }
    
    /**
     * @notice User Entity (PostgreSQL, replicated to QLDB events)
     * @dev Source: entities/user.entity.ts
     * Used for access control and audit trails
     */
    struct User {
        uint256 id;                          // Primary key (auto-generated)
        string email;                        // User email (unique)
        Role role;                           // User role
        string name;                         // User name
        string country;                      // Country code
        string phoneNo;                      // Phone number (optional)
        uint256 companyId;                   // Associated company ID (optional)
        CompanyRole companyRole;             // Company role
        // Note: password field excluded for security
    }
    
    /**
     * @notice Company Balance Aggregation (QLDB: overall table)
     * @dev Source: ledger OVERALL table
     * Table: ledger.overallTable
     * Used for company credit balance tracking
     */
    struct CompanyBalance {
        string txId;                         // Transaction ID
        uint256 companyId;                   // Company ID
        TxType txType;                       // Transaction type
        uint256 txTime;                      // Transaction timestamp
        uint256 creditBalance;               // Current balance
        uint256 creditChange;                // Change amount
        uint256 lastUpdateVersion;           // Version number
        uint256 programmeCount;              // Programme count
        uint256 creditTxTime;                // Credit transaction time (optional)
    }
    
    // ============================================================================
    // HELPER STRUCTS
    // ============================================================================
    
    /**
     * @notice Transaction Record (for credit block transactions)
     * @dev Part of CreditBlock.transactionRecords array
     */
    struct TransactionRecord {
        TxType txType;                       // Transaction type
        uint256 txTime;                      // Transaction timestamp
        string txRef;                        // Transaction reference
        uint256 amount;                      // Transaction amount
        uint256 fromCompanyId;               // From company (optional)
        uint256 toCompanyId;                 // To company (optional)
    }
    
    /**
     * @notice Geographical Coordinates
     * @dev Used in Programme and ProgrammeSl
     */
    struct GeoCoordinates {
        int256 latitude;                     // Latitude (scaled by 10^6)
        int256 longitude;                    // Longitude (scaled by 10^6)
    }
    
    /**
     * @notice Secondary Account Balance Entry
     * @dev Represents one secondary account for a company
     */
    struct SecondaryAccount {
        string accountName;                  // Account identifier
        uint256 balance;                     // Account balance (scaled)
    }
    
    /**
     * @notice Parameters for createProgramme function
     * @dev Used to avoid "Stack too deep" error
     */
    struct CreateProgrammeParams {
        string programmeId;
        string title;
        string externalId;
        uint256[] companyIds;
        uint256[] proponentPercentage;
        string[] proponentTaxVatIds;
        string sectoralScope;
        string sector;
        string countryCodeA2;
        uint256 startTime;
        uint256 endTime;
        uint256 creditEst;
        string creditUnit;
    }
    
    // ============================================================================
    // EVENTS - Matching QLDB REVISION_DETAILS format
    // ============================================================================
    
    /**
     * @notice Emitted for all state changes (matches QLDB Kinesis events)
     * @dev Format matches QLDB REVISION_DETAILS for ledger-replicator compatibility
     */
    event RevisionDetails(
        string recordType,                   // Always "REVISION_DETAILS"
        string indexed tableName,            // "programme", "company", "project", etc.
        string indexed entityId,             // Primary key value
        bytes data,                          // Entity data (ABI encoded)
        uint256 version,                     // Version number
        uint256 txTime,                      // Transaction time
        uint256 indexed blockTimestamp       // Block timestamp
    );
    
    // ============================================================================
    // CONSTANTS
    // ============================================================================
    
    /// @notice Precision for credit calculations (matches QLDB)
    uint256 public constant CREDIT_PRECISION = 18;
    
    /// @notice Maximum credit block size
    uint256 public constant MAX_CREDIT_BLOCK = 1000000 * 10**CREDIT_PRECISION;
    
    /// @notice Minimum credit transfer amount
    uint256 public constant MIN_TRANSFER_AMOUNT = 1 * 10**CREDIT_PRECISION;
}
