// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../core/AccessControl.sol";
import "../core/ValidationRules.sol";

/**
 * @title ProjectLifecycleSlim
 * @notice Simplified project lifecycle management (under 24KB)
 * @dev Stage transitions for projects and programmes
 */
contract ProjectLifecycleSlim is CarbonAccessControl, ValidationRules {
    
    // State Variables
    mapping(string => ProjectProposalStage[]) public projectStageHistory;
    mapping(string => ProgrammeStage[]) public programmeStageHistory;
    mapping(string => mapping(uint8 => uint256)) public stageTransitionTime;
    mapping(string => mapping(uint8 => address)) public stageTransitionInitiator;
    mapping(ProjectProposalStage => mapping(ProjectProposalStage => bool)) private validProjectTransitions;
    mapping(ProgrammeStage => mapping(ProgrammeStage => bool)) private validProgrammeTransitions;
    
    // Events
    event ProjectStageChanged(string indexed entityId, ProjectProposalStage indexed oldStage, ProjectProposalStage indexed newStage, TxType txType, address initiator, uint256 timestamp);
    event ProgrammeStageChanged(string indexed programmeId, ProgrammeStage indexed oldStage, ProgrammeStage indexed newStage, TxType txType, address initiator, uint256 timestamp);
    event ValidationReportSubmitted(string indexed entityId, address indexed certifier, uint256 timestamp);
    event ProjectAuthorized(string indexed entityId, address indexed authorizer, uint256 creditEst, uint256 timestamp);
    
    constructor() CarbonAccessControl() {
        _initTransitions();
    }
    
    function _initTransitions() private {
        // SLCF Path
        validProjectTransitions[ProjectProposalStage.PENDING][ProjectProposalStage.SUBMITTED_INF] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_INF][ProjectProposalStage.APPROVED_INF] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_INF][ProjectProposalStage.REJECTED_INF] = true;
        validProjectTransitions[ProjectProposalStage.APPROVED_INF][ProjectProposalStage.SUBMITTED_COST_QUOTATION] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_COST_QUOTATION][ProjectProposalStage.SUBMITTED_PROPOSAL] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_PROPOSAL][ProjectProposalStage.SUBMITTED_VALIDATION_AGREEMENT] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_VALIDATION_AGREEMENT][ProjectProposalStage.ACCEPTED_PROPOSAL] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_VALIDATION_AGREEMENT][ProjectProposalStage.REJECTED_PROPOSAL] = true;
        validProjectTransitions[ProjectProposalStage.ACCEPTED_PROPOSAL][ProjectProposalStage.SUBMITTED_CMA] = true;
        validProjectTransitions[ProjectProposalStage.REJECTED_CMA][ProjectProposalStage.SUBMITTED_CMA] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_CMA][ProjectProposalStage.APPROVED_CMA] = true;
        validProjectTransitions[ProjectProposalStage.SUBMITTED_CMA][ProjectProposalStage.REJECTED_CMA] = true;
        validProjectTransitions[ProjectProposalStage.APPROVED_CMA][ProjectProposalStage.VALIDATION_PENDING] = true;
        validProjectTransitions[ProjectProposalStage.REJECTED_VALIDATION][ProjectProposalStage.VALIDATION_PENDING] = true;
        validProjectTransitions[ProjectProposalStage.VALIDATION_PENDING][ProjectProposalStage.AUTHORISED] = true;
        validProjectTransitions[ProjectProposalStage.VALIDATION_PENDING][ProjectProposalStage.REJECTED_VALIDATION] = true;
        
        // Legacy Path (Project-based) - QLDB: updateProjectProposalStage
        // PENDING → APPROVED/REJECTED (via APPROVE_INF/REJECT_INF)
        validProjectTransitions[ProjectProposalStage.PENDING][ProjectProposalStage.APPROVED] = true;
        validProjectTransitions[ProjectProposalStage.PENDING][ProjectProposalStage.REJECTED] = true;
        // APPROVED → PDD_SUBMITTED (via CREATE_PDD)
        validProjectTransitions[ProjectProposalStage.APPROVED][ProjectProposalStage.PDD_SUBMITTED] = true;
        // PDD flow
        validProjectTransitions[ProjectProposalStage.PDD_SUBMITTED][ProjectProposalStage.PDD_APPROVED_BY_CERTIFIER] = true;
        validProjectTransitions[ProjectProposalStage.PDD_SUBMITTED][ProjectProposalStage.PDD_REJECTED_BY_CERTIFIER] = true;
        validProjectTransitions[ProjectProposalStage.PDD_REJECTED_BY_CERTIFIER][ProjectProposalStage.PDD_SUBMITTED] = true;
        validProjectTransitions[ProjectProposalStage.PDD_APPROVED_BY_CERTIFIER][ProjectProposalStage.PDD_APPROVED_BY_DNA] = true;
        validProjectTransitions[ProjectProposalStage.PDD_APPROVED_BY_CERTIFIER][ProjectProposalStage.PDD_REJECTED_BY_DNA] = true;
        validProjectTransitions[ProjectProposalStage.PDD_REJECTED_BY_DNA][ProjectProposalStage.PDD_SUBMITTED] = true;
        validProjectTransitions[ProjectProposalStage.PDD_APPROVED_BY_DNA][ProjectProposalStage.VALIDATION_REPORT_SUBMITTED] = true;
        // VALIDATION_REPORT_SUBMITTED → AUTHORISED (approve) or VALIDATION_DNA_REJECTED (reject)
        // QLDB: APPROVE_VALIDATION goes directly to AUTHORISED
        validProjectTransitions[ProjectProposalStage.VALIDATION_REPORT_SUBMITTED][ProjectProposalStage.AUTHORISED] = true;
        validProjectTransitions[ProjectProposalStage.VALIDATION_REPORT_SUBMITTED][ProjectProposalStage.VALIDATION_DNA_REJECTED] = true;
        validProjectTransitions[ProjectProposalStage.VALIDATION_DNA_REJECTED][ProjectProposalStage.VALIDATION_REPORT_SUBMITTED] = true;
        
        // Programme transitions
        validProgrammeTransitions[ProgrammeStage.AWAITING_AUTHORIZATION][ProgrammeStage.AUTHORISED] = true;
        validProgrammeTransitions[ProgrammeStage.AWAITING_AUTHORIZATION][ProgrammeStage.REJECTED] = true;
    }
    
    // Internal helpers
    function _getProjectStage(string memory id) internal view returns (ProjectProposalStage) {
        if (projectStageHistory[id].length == 0) return ProjectProposalStage.PENDING;
        return projectStageHistory[id][projectStageHistory[id].length - 1];
    }
    
    function _getProgrammeStage(string memory id) internal view returns (ProgrammeStage) {
        if (programmeStageHistory[id].length == 0) return ProgrammeStage.AWAITING_AUTHORIZATION;
        return programmeStageHistory[id][programmeStageHistory[id].length - 1];
    }
    
    function _transition(string memory id, ProjectProposalStage newStage, TxType txType) internal {
        ProjectProposalStage oldStage = _getProjectStage(id);
        projectStageHistory[id].push(newStage);
        stageTransitionTime[id][uint8(newStage)] = block.timestamp;
        stageTransitionInitiator[id][uint8(newStage)] = msg.sender;
        emit ProjectStageChanged(id, oldStage, newStage, txType, msg.sender, block.timestamp);
    }
    
    function _transitionProgramme(string memory id, ProgrammeStage newStage, TxType txType) internal {
        ProgrammeStage oldStage = _getProgrammeStage(id);
        programmeStageHistory[id].push(newStage);
        emit ProgrammeStageChanged(id, oldStage, newStage, txType, msg.sender, block.timestamp);
    }
    
    // SLCF Path functions - Roles verified against programme-sl.service.ts
    
    /// @notice Create/Submit INF - PROJECT_DEVELOPER
    function submitINF(string memory id) external onlyDeveloper returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.PENDING, "Invalid stage");
        _transition(id, ProjectProposalStage.SUBMITTED_INF, TxType.CREATE_SL);
        return true;
    }
    
    /// @notice Approve/Reject INF - CLIMATE_FUND (QLDB: approveINF/rejectINF)
    function processINF(string memory id, bool approve) external onlyClimateFund returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.SUBMITTED_INF, "Invalid stage");
        _transition(id, approve ? ProjectProposalStage.APPROVED_INF : ProjectProposalStage.REJECTED_INF, approve ? TxType.APPROVE_INF : TxType.REJECT_INF);
        return true;
    }
    
    /// @notice Submit Cost Quotation - CLIMATE_FUND (QLDB: createCostQuotation)
    function submitCostQuotation(string memory id) external onlyClimateFund returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.APPROVED_INF, "Invalid stage");
        _transition(id, ProjectProposalStage.SUBMITTED_COST_QUOTATION, TxType.CREATE_COST_QUOTATION);
        return true;
    }
    
    /// @notice Submit Project Proposal - CLIMATE_FUND (QLDB: createProjectProposal)
    function submitProjectProposal(string memory id) external onlyClimateFund returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.SUBMITTED_COST_QUOTATION, "Invalid stage");
        _transition(id, ProjectProposalStage.SUBMITTED_PROPOSAL, TxType.CREATE_PROJECT_PROPOSAL);
        return true;
    }
    
    /// @notice Submit Validation Agreement - CLIMATE_FUND (QLDB: createValidationAgreement)
    function submitValidationAgreement(string memory id) external onlyClimateFund returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.SUBMITTED_PROPOSAL, "Invalid stage");
        _transition(id, ProjectProposalStage.SUBMITTED_VALIDATION_AGREEMENT, TxType.CREATE_VALIDATION_AGREEMENT);
        return true;
    }
    
    /// @notice Approve/Reject Proposal - PROJECT_DEVELOPER (QLDB: approveProposal/rejectProposal)
    function processProposal(string memory id, bool accept) external onlyDeveloper returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.SUBMITTED_VALIDATION_AGREEMENT, "Invalid stage");
        _transition(id, accept ? ProjectProposalStage.ACCEPTED_PROPOSAL : ProjectProposalStage.REJECTED_PROPOSAL, accept ? TxType.APPROVE_PROPOSAL : TxType.REJECT_PROPOSAL);
        return true;
    }
    
    /// @notice Submit CMA - PROJECT_DEVELOPER (QLDB: createCMA)
    function submitCMA(string memory id) external onlyDeveloper returns (bool) {
        ProjectProposalStage s = _getProjectStage(id);
        require(s == ProjectProposalStage.ACCEPTED_PROPOSAL || s == ProjectProposalStage.REJECTED_CMA, "Invalid stage");
        _transition(id, ProjectProposalStage.SUBMITTED_CMA, TxType.CREATE_CMA);
        return true;
    }
    
    /// @notice Approve/Reject CMA - CLIMATE_FUND (QLDB: approveCMA/rejectCMA)
    function processCMA(string memory id, bool approve) external onlyClimateFund returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.SUBMITTED_CMA, "Invalid stage");
        _transition(id, approve ? ProjectProposalStage.APPROVED_CMA : ProjectProposalStage.REJECTED_CMA, approve ? TxType.APPROVE_CMA : TxType.REJECT_CMA);
        return true;
    }
    
    /// @notice Submit Validation Report - CLIMATE_FUND (QLDB: createValidationReport)
    function submitValidationReport(string memory id) external onlyClimateFund returns (bool) {
        ProjectProposalStage s = _getProjectStage(id);
        require(s == ProjectProposalStage.APPROVED_CMA || s == ProjectProposalStage.REJECTED_VALIDATION, "Invalid stage");
        _transition(id, ProjectProposalStage.VALIDATION_PENDING, TxType.CREATE_VALIDATION_REPORT);
        emit ValidationReportSubmitted(id, msg.sender, block.timestamp);
        return true;
    }
    
    function processValidation(string memory id, bool approve, uint256 creditEst) external onlyExecutiveCommittee returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.VALIDATION_PENDING, "Invalid stage");
        _transition(id, approve ? ProjectProposalStage.AUTHORISED : ProjectProposalStage.REJECTED_VALIDATION, approve ? TxType.APPROVE_VALIDATION : TxType.REJECT_VALIDATION);
        if (approve) emit ProjectAuthorized(id, msg.sender, creditEst, block.timestamp);
        return true;
    }
    
    // Legacy Path functions
    
    /**
     * @notice Approve/Reject project from PENDING (Legacy path first step)
     * @dev QLDB: PENDING → APPROVED/REJECTED via APPROVE_INF/REJECT_INF
     */
    function processProjectApproval(string memory id, bool approve) external onlyDNA returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.PENDING, "Invalid stage");
        _transition(id, approve ? ProjectProposalStage.APPROVED : ProjectProposalStage.REJECTED, approve ? TxType.APPROVE_INF : TxType.REJECT_INF);
        return true;
    }
    
    /**
     * @notice Submit PDD (Legacy path)
     * @dev QLDB: APPROVED/PDD_REJECTED_BY_* → PDD_SUBMITTED
     */
    function submitPDD(string memory id) external onlyDeveloper returns (bool) {
        ProjectProposalStage s = _getProjectStage(id);
        require(s == ProjectProposalStage.APPROVED || s == ProjectProposalStage.PDD_REJECTED_BY_CERTIFIER || s == ProjectProposalStage.PDD_REJECTED_BY_DNA, "Invalid stage");
        _transition(id, ProjectProposalStage.PDD_SUBMITTED, TxType.CREATE_PDD);
        return true;
    }
    
    function processPDDByCertifier(string memory id, bool approve) external onlyCertifier returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.PDD_SUBMITTED, "Invalid stage");
        _transition(id, approve ? ProjectProposalStage.PDD_APPROVED_BY_CERTIFIER : ProjectProposalStage.PDD_REJECTED_BY_CERTIFIER, approve ? TxType.APPROVE_PDD_BY_IC : TxType.REJECT_PDD_BY_IC);
        return true;
    }
    
    function processPDDByDNA(string memory id, bool approve) external onlyDNA returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.PDD_APPROVED_BY_CERTIFIER, "Invalid stage");
        _transition(id, approve ? ProjectProposalStage.PDD_APPROVED_BY_DNA : ProjectProposalStage.PDD_REJECTED_BY_DNA, approve ? TxType.APPROVE_PDD_BY_DNA : TxType.REJECT_PDD_BY_DNA);
        return true;
    }
    
    function submitLegacyValidationReport(string memory id) external onlyCertifier returns (bool) {
        ProjectProposalStage s = _getProjectStage(id);
        require(s == ProjectProposalStage.PDD_APPROVED_BY_DNA || s == ProjectProposalStage.VALIDATION_DNA_REJECTED, "Invalid stage");
        _transition(id, ProjectProposalStage.VALIDATION_REPORT_SUBMITTED, TxType.CREATE_VALIDATION_REPORT);
        emit ValidationReportSubmitted(id, msg.sender, block.timestamp);
        return true;
    }
    
    /**
     * @notice Process Legacy Validation (final authorization step)
     * @dev QLDB: VALIDATION_REPORT_SUBMITTED → AUTHORISED (approve) or VALIDATION_DNA_REJECTED (reject)
     * Note: In QLDB, APPROVE_VALIDATION goes directly to AUTHORISED
     */
    function processLegacyValidation(string memory id, bool approve, uint256 creditEst) external onlyDNA returns (bool) {
        require(_getProjectStage(id) == ProjectProposalStage.VALIDATION_REPORT_SUBMITTED, "Invalid stage");
        // QLDB goes directly to AUTHORISED on approval
        _transition(id, approve ? ProjectProposalStage.AUTHORISED : ProjectProposalStage.VALIDATION_DNA_REJECTED, approve ? TxType.APPROVE_VALIDATION : TxType.REJECT_VALIDATION);
        if (approve) emit ProjectAuthorized(id, msg.sender, creditEst, block.timestamp);
        return true;
    }
    
    // Programme functions
    function authorizeProgramme(string memory id) external onlyDNA returns (bool) {
        require(_getProgrammeStage(id) == ProgrammeStage.AWAITING_AUTHORIZATION, "Invalid stage");
        _transitionProgramme(id, ProgrammeStage.AUTHORISED, TxType.AUTH);
        return true;
    }
    
    function rejectProgramme(string memory id) external onlyDNA returns (bool) {
        require(_getProgrammeStage(id) == ProgrammeStage.AWAITING_AUTHORIZATION, "Invalid stage");
        _transitionProgramme(id, ProgrammeStage.REJECTED, TxType.REJECT);
        return true;
    }
    
    // Generic transition
    function transitionProjectStage(string memory id, ProjectProposalStage newStage, TxType txType) external onlyAuthorizationRoles returns (bool) {
        require(validProjectTransitions[_getProjectStage(id)][newStage], "Invalid transition");
        _transition(id, newStage, txType);
        return true;
    }
    
    // View functions
    function getCurrentProjectStage(string memory id) external view returns (ProjectProposalStage) { return _getProjectStage(id); }
    function getCurrentProgrammeStage(string memory id) external view returns (ProgrammeStage) { return _getProgrammeStage(id); }
    function getProjectStageHistory(string memory id) external view returns (ProjectProposalStage[] memory) { return projectStageHistory[id]; }
    function getProgrammeStageHistory(string memory id) external view returns (ProgrammeStage[] memory) { return programmeStageHistory[id]; }
    function isValidProjectTransition(ProjectProposalStage from, ProjectProposalStage to) external view returns (bool) { return validProjectTransitions[from][to]; }
    function isValidProgrammeTransition(ProgrammeStage from, ProgrammeStage to) external view returns (bool) { return validProgrammeTransitions[from][to]; }
    function isProjectAuthorized(string memory id) external view returns (bool) { ProjectProposalStage s = _getProjectStage(id); return s == ProjectProposalStage.AUTHORISED || s == ProjectProposalStage.AUTHORIZED; }
    function isProgrammeAuthorized(string memory id) external view returns (bool) { return _getProgrammeStage(id) == ProgrammeStage.AUTHORISED; }
    
    function initializeProjectStage(string memory id) external onlyAuthorizationRoles {
        require(projectStageHistory[id].length == 0, "Already init");
        projectStageHistory[id].push(ProjectProposalStage.PENDING);
        emit ProjectStageChanged(id, ProjectProposalStage.PENDING, ProjectProposalStage.PENDING, TxType.CREATE, msg.sender, block.timestamp);
    }
    
    function initializeProgrammeStage(string memory id) external onlyAuthorizationRoles {
        require(programmeStageHistory[id].length == 0, "Already init");
        programmeStageHistory[id].push(ProgrammeStage.AWAITING_AUTHORIZATION);
        emit ProgrammeStageChanged(id, ProgrammeStage.AWAITING_AUTHORIZATION, ProgrammeStage.AWAITING_AUTHORIZATION, TxType.CREATE, msg.sender, block.timestamp);
    }
}
