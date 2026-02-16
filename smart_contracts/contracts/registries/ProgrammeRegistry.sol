// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../core/AccessControl.sol";
import "../core/ValidationRules.sol";
import "./CompanyRegistry.sol";

/**
 * @title ProgrammeRegistry
 * @notice Registry for Programme, Project, and ProgrammeSL - Split from CarbonRegistryCore
 * @dev Implements QLDB tables: programme, project, programmesl
 */
contract ProgrammeRegistry is CarbonAccessControl, ValidationRules {
    
    // ============================================================================
    // STATE VARIABLES - Programme
    // ============================================================================
    
    mapping(string => Programme) private programmes;
    mapping(string => string) private externalIdToProgrammeId;
    string[] private programmeIds;
    mapping(string => bool) private _programmeExists;
    uint256 public totalProgrammes;
    
    // ============================================================================
    // STATE VARIABLES - Project
    // ============================================================================
    
    mapping(string => Project) private projects;
    string[] private projectRefIds;
    mapping(string => bool) private _projectExists;
    uint256 public totalProjects;
    
    // ============================================================================
    // STATE VARIABLES - ProgrammeSL
    // ============================================================================
    
    mapping(string => ProgrammeSl) private programmesSl;
    string[] private programmeSlIds;
    mapping(string => bool) private _programmeSlExists;
    uint256 public totalProgrammesSl;
    
    // ============================================================================
    // EXTERNAL CONTRACT REFERENCE
    // ============================================================================
    
    CompanyRegistry public companyRegistry;
    
    // ============================================================================
    // EVENTS
    // ============================================================================
    
    event ProgrammeCreated(string indexed programmeId, string title, uint256[] companyIds, ProgrammeStage stage, uint256 timestamp);
    event ProgrammeUpdated(string indexed programmeId, TxType txType, uint256 timestamp);
    event ProgrammeStageChanged(string indexed programmeId, ProgrammeStage oldStage, ProgrammeStage newStage, uint256 timestamp);
    
    event ProjectCreated(string indexed refId, string title, uint256 indexed companyId, ProjectProposalStage stage, uint256 timestamp);
    event ProjectUpdated(string indexed refId, TxType txType, uint256 timestamp);
    event ProjectStageChanged(string indexed refId, ProjectProposalStage oldStage, ProjectProposalStage newStage, uint256 timestamp);
    
    event ProgrammeSlCreated(string indexed programmeId, string title, uint256 indexed companyId, uint256 timestamp);
    event ProgrammeSlUpdated(string indexed programmeId, TxType txType, uint256 timestamp);
    
    // ============================================================================
    // CONSTRUCTOR
    // ============================================================================
    
    constructor() CarbonAccessControl() {}
    
    /**
     * @notice Set company registry reference
     */
    function setCompanyRegistry(address _companyRegistry) external onlyRole(ROOT_ROLE) {
        companyRegistry = CompanyRegistry(_companyRegistry);
    }
    
    // ============================================================================
    // PROGRAMME OPERATIONS
    // ============================================================================
    
    function createProgramme(
        string memory programmeId,
        string memory title,
        string memory externalId,
        uint256[] memory companyIds,
        uint256[] memory proponentPercentage,
        string[] memory proponentTaxVatIds,
        string memory sectoralScope,
        string memory sector,
        string memory countryCodeA2,
        uint256 startTime,
        uint256 endTime,
        uint256 creditEst,
        string memory creditUnit
    ) external onlyDeveloper returns (bool) {
        validateNonEmptyString(programmeId);
        validateNonEmptyString(title);
        validateNonEmptyArray(companyIds.length);
        validateArrayLengths(companyIds.length, proponentPercentage.length);
        validatePercentageSum(proponentPercentage);
        validateDateRange(startTime, endTime);
        
        require(proponentTaxVatIds.length == companyIds.length, "ProgrammeRegistry: TaxVatIds mismatch");
        require(!_programmeExists[programmeId], "ProgrammeRegistry: Programme exists");
        
        if (bytes(externalId).length > 0) {
            require(bytes(externalIdToProgrammeId[externalId]).length == 0, "ProgrammeRegistry: ExternalId exists");
            externalIdToProgrammeId[externalId] = programmeId;
        }
        
        // Validate companies via CompanyRegistry
        for (uint256 i = 0; i < companyIds.length; i++) {
            require(companyRegistry.companyExists(companyIds[i]), "ProgrammeRegistry: Company not found");
            require(companyRegistry.isCompanyActiveById(companyIds[i]), "ProgrammeRegistry: Company not active");
        }
        
        _createProgrammeStorage(programmeId, title, externalId, companyIds, proponentPercentage, 
                                proponentTaxVatIds, sectoralScope, sector, countryCodeA2, 
                                startTime, endTime, creditEst, creditUnit);
        
        // Increment programme count for each company
        for (uint256 i = 0; i < companyIds.length; i++) {
            companyRegistry.incrementProgrammeCount(companyIds[i]);
        }
        
        emit ProgrammeCreated(programmeId, title, companyIds, ProgrammeStage.AWAITING_AUTHORIZATION, block.timestamp);
        return true;
    }
    
    function _createProgrammeStorage(
        string memory programmeId,
        string memory title,
        string memory externalId,
        uint256[] memory companyIds,
        uint256[] memory proponentPercentage,
        string[] memory proponentTaxVatIds,
        string memory sectoralScope,
        string memory sector,
        string memory countryCodeA2,
        uint256 startTime,
        uint256 endTime,
        uint256 creditEst,
        string memory creditUnit
    ) internal {
        Programme storage programme = programmes[programmeId];
        programme.programmeId = programmeId;
        programme.title = title;
        programme.externalId = externalId;
        programme.companyId = companyIds;
        programme.proponentPercentage = proponentPercentage;
        programme.proponentTaxVatId = proponentTaxVatIds;
        programme.sectoralScope = sectoralScope;
        programme.sector = sector;
        programme.countryCodeA2 = countryCodeA2;
        programme.startTime = startTime;
        programme.endTime = endTime;
        programme.creditEst = creditEst;
        programme.creditUnit = creditUnit;
        programme.currentStage = ProgrammeStage.AWAITING_AUTHORIZATION;
        programme.txType = TxType.CREATE;
        programme.txTime = block.timestamp;
        programme.createdTime = block.timestamp;
        programme.creditBalance = 0;
        programme.creditIssued = 0;
        programme.creditOwnerPercentage = proponentPercentage;
        programme.article6trade = true;
        programme.creditRetired = new uint256[](companyIds.length);
        programme.creditFrozen = new uint256[](companyIds.length);
        programme.creditTransferred = new uint256[](companyIds.length);
        
        _programmeExists[programmeId] = true;
        programmeIds.push(programmeId);
        totalProgrammes++;
    }
    
    function authorizeProgramme(string memory programmeId) external onlyDNA {
        require(_programmeExists[programmeId], "ProgrammeRegistry: Not found");
        
        Programme storage programme = programmes[programmeId];
        ProgrammeStage oldStage = programme.currentStage;
        
        require(oldStage == ProgrammeStage.AWAITING_AUTHORIZATION, "ProgrammeRegistry: Not awaiting auth");
        
        programme.currentStage = ProgrammeStage.AUTHORISED;
        programme.txType = TxType.AUTH;
        programme.txTime = block.timestamp;
        programme.authTime = block.timestamp;
        
        emit ProgrammeStageChanged(programmeId, oldStage, ProgrammeStage.AUTHORISED, block.timestamp);
        emit ProgrammeUpdated(programmeId, TxType.AUTH, block.timestamp);
    }
    
    function rejectProgramme(string memory programmeId, string memory txRef) external onlyDNA {
        require(_programmeExists[programmeId], "ProgrammeRegistry: Not found");
        
        Programme storage programme = programmes[programmeId];
        ProgrammeStage oldStage = programme.currentStage;
        
        require(oldStage == ProgrammeStage.AWAITING_AUTHORIZATION, "ProgrammeRegistry: Not awaiting auth");
        
        programme.currentStage = ProgrammeStage.REJECTED;
        programme.txType = TxType.REJECT;
        programme.txRef = txRef;
        programme.txTime = block.timestamp;
        
        emit ProgrammeStageChanged(programmeId, oldStage, ProgrammeStage.REJECTED, block.timestamp);
        emit ProgrammeUpdated(programmeId, TxType.REJECT, block.timestamp);
    }
    
    function updateProgrammeCredits(
        string memory programmeId,
        uint256 creditBalance,
        uint256 creditIssued,
        TxType txType
    ) external onlyAuthorizationRoles {
        require(_programmeExists[programmeId], "ProgrammeRegistry: Not found");
        
        Programme storage programme = programmes[programmeId];
        programme.creditBalance = creditBalance;
        programme.creditIssued = creditIssued;
        programme.txType = txType;
        programme.txTime = block.timestamp;
        programme.creditUpdateTime = block.timestamp;
        
        emit ProgrammeUpdated(programmeId, txType, block.timestamp);
    }
    
    // ============================================================================
    // PROJECT OPERATIONS
    // ============================================================================
    
    function createProject(
        string memory refId,
        string memory title,
        uint256 companyId,
        uint256[] memory independentCertifiers,
        string memory sector,
        string memory sectoralScope
    ) external onlyDeveloper returns (bool) {
        validateNonEmptyString(refId);
        validateNonEmptyString(title);
        
        require(!_projectExists[refId], "ProgrammeRegistry: Project exists");
        require(companyRegistry.companyExists(companyId), "ProgrammeRegistry: Company not found");
        require(companyRegistry.getCompanyRole(companyId) == CompanyRole.PROJECT_DEVELOPER, "ProgrammeRegistry: Not developer");
        require(companyRegistry.isCompanyActiveById(companyId), "ProgrammeRegistry: Company not active");
        
        for (uint256 i = 0; i < independentCertifiers.length; i++) {
            require(companyRegistry.companyExists(independentCertifiers[i]), "ProgrammeRegistry: Certifier not found");
            require(companyRegistry.getCompanyRole(independentCertifiers[i]) == CompanyRole.INDEPENDENT_CERTIFIER, "ProgrammeRegistry: Invalid certifier");
        }
        
        Project storage project = projects[refId];
        project.refId = refId;
        project.title = title;
        project.companyId = companyId;
        project.independentCertifiers = independentCertifiers;
        project.sector = sector;
        project.sectoralScope = sectoralScope;
        project.projectProposalStage = ProjectProposalStage.PENDING;
        project.txType = TxType.CREATE_PROJECT;
        project.txTime = block.timestamp;
        project.createTime = block.timestamp;
        project.updateTime = block.timestamp;
        
        _projectExists[refId] = true;
        projectRefIds.push(refId);
        totalProjects++;
        
        emit ProjectCreated(refId, title, companyId, ProjectProposalStage.PENDING, block.timestamp);
        return true;
    }
    
    function updateProjectStage(
        string memory refId,
        ProjectProposalStage newStage,
        TxType txType
    ) external onlyAuthorizationRoles {
        require(_projectExists[refId], "ProgrammeRegistry: Project not found");
        
        Project storage project = projects[refId];
        ProjectProposalStage oldStage = project.projectProposalStage;
        
        project.projectProposalStage = newStage;
        project.txType = txType;
        project.txTime = block.timestamp;
        project.updateTime = block.timestamp;
        
        if (newStage == ProjectProposalStage.AUTHORISED) {
            project.projectAuthorizationTime = block.timestamp;
        }
        
        emit ProjectStageChanged(refId, oldStage, newStage, block.timestamp);
        emit ProjectUpdated(refId, txType, block.timestamp);
    }
    
    function updateProjectCredits(
        string memory refId,
        uint256 creditBalance,
        uint256 creditIssued,
        uint256 creditRetired,
        uint256 creditTransferred,
        TxType txType
    ) external onlyAuthorizationRoles {
        require(_projectExists[refId], "ProgrammeRegistry: Project not found");
        
        Project storage project = projects[refId];
        project.creditBalance = creditBalance;
        project.creditIssued = creditIssued;
        project.creditRetired = creditRetired;
        project.creditTransferred = creditTransferred;
        project.txType = txType;
        project.txTime = block.timestamp;
        project.updateTime = block.timestamp;
        
        emit ProjectUpdated(refId, txType, block.timestamp);
    }
    
    // ============================================================================
    // PROGRAMME SL OPERATIONS
    // ============================================================================
    
    function createProgrammeSl(
        string memory programmeId,
        string memory title,
        uint256 companyId,
        string memory sector,
        string memory projectDescription
    ) external onlyDeveloper returns (bool) {
        validateNonEmptyString(programmeId);
        validateNonEmptyString(title);
        
        require(!_programmeSlExists[programmeId], "ProgrammeRegistry: ProgrammeSl exists");
        require(companyRegistry.companyExists(companyId), "ProgrammeRegistry: Company not found");
        require(companyRegistry.isCompanyActiveById(companyId), "ProgrammeRegistry: Company not active");
        
        ProgrammeSl storage programmeSl = programmesSl[programmeId];
        programmeSl.programmeId = programmeId;
        programmeSl.title = title;
        programmeSl.companyId = companyId;
        programmeSl.sector = sector;
        programmeSl.projectDescription = projectDescription;
        programmeSl.projectProposalStage = ProjectProposalStage.PENDING;
        programmeSl.txType = TxType.CREATE_SL;
        programmeSl.txTime = block.timestamp;
        programmeSl.createdTime = block.timestamp;
        programmeSl.updatedTime = block.timestamp;
        
        _programmeSlExists[programmeId] = true;
        programmeSlIds.push(programmeId);
        totalProgrammesSl++;
        
        emit ProgrammeSlCreated(programmeId, title, companyId, block.timestamp);
        return true;
    }
    
    function updateProgrammeSlStage(
        string memory programmeId,
        ProjectProposalStage newStage,
        TxType txType
    ) external onlyAuthorizationRoles {
        require(_programmeSlExists[programmeId], "ProgrammeRegistry: ProgrammeSl not found");
        
        ProgrammeSl storage programmeSl = programmesSl[programmeId];
        programmeSl.projectProposalStage = newStage;
        programmeSl.txType = txType;
        programmeSl.txTime = block.timestamp;
        programmeSl.updatedTime = block.timestamp;
        
        if (newStage == ProjectProposalStage.AUTHORISED) {
            programmeSl.authTime = block.timestamp;
        }
        
        emit ProgrammeSlUpdated(programmeId, txType, block.timestamp);
    }
    
    function updateProgrammeSlCredits(
        string memory programmeId,
        uint256 creditBalance,
        uint256 creditIssued,
        TxType txType
    ) external onlyAuthorizationRoles {
        require(_programmeSlExists[programmeId], "ProgrammeRegistry: ProgrammeSl not found");
        
        ProgrammeSl storage programmeSl = programmesSl[programmeId];
        programmeSl.creditBalance = creditBalance;
        programmeSl.creditIssued = creditIssued;
        programmeSl.txType = txType;
        programmeSl.txTime = block.timestamp;
        programmeSl.creditUpdateTime = block.timestamp;
        
        emit ProgrammeSlUpdated(programmeId, txType, block.timestamp);
    }
    
    // ============================================================================
    // VIEW FUNCTIONS
    // ============================================================================
    
    function getProgramme(string memory programmeId) external view returns (Programme memory) {
        require(_programmeExists[programmeId], "ProgrammeRegistry: Not found");
        return programmes[programmeId];
    }
    
    function programmeExists(string memory programmeId) external view returns (bool) {
        return _programmeExists[programmeId];
    }
    
    function getProject(string memory refId) external view returns (Project memory) {
        require(_projectExists[refId], "ProgrammeRegistry: Not found");
        return projects[refId];
    }
    
    function projectExists(string memory refId) external view returns (bool) {
        return _projectExists[refId];
    }
    
    function isProjectAuthorized(string memory refId) external view returns (bool) {
        if (!_projectExists[refId]) return false;
        return isStageAuthorized(projects[refId].projectProposalStage);
    }
    
    function getProgrammeSl(string memory programmeId) external view returns (ProgrammeSl memory) {
        require(_programmeSlExists[programmeId], "ProgrammeRegistry: Not found");
        return programmesSl[programmeId];
    }
    
    function programmeSlExists(string memory programmeId) external view returns (bool) {
        return _programmeSlExists[programmeId];
    }
    
    function getAllProgrammeIds() external view returns (string[] memory) {
        return programmeIds;
    }
    
    function getAllProjectRefIds() external view returns (string[] memory) {
        return projectRefIds;
    }
    
    function getAllProgrammeSlIds() external view returns (string[] memory) {
        return programmeSlIds;
    }
}
