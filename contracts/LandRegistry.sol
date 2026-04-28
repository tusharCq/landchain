// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title LandRegistry
 * @dev Blockchain-based land registry system
 *      Supports land registration, ownership transfer with 3-party approval,
 *      government registrar role, and IPFS document storage.
 *
 * Deploy on: Polygon Amoy Testnet (chainId: 80002)
 *            or Ethereum Sepolia Testnet (chainId: 11155111)
 */
contract LandRegistry {

    // ─── ROLES ──────────────────────────────────────────────────────────────
    address public admin;
    mapping(address => bool) public isRegistrar; // government registrars

    // ─── DATA STRUCTURES ────────────────────────────────────────────────────

    enum LandStatus { Active, TransferPending, Frozen }
    enum TransferStatus { PendingRegistrar, PendingBuyer, Completed, Rejected }

    struct LandParcel {
        uint256 parcelId;
        string  surveyNumber;    // e.g. "42/7A"
        string  district;
        string  fullAddress;
        uint256 areaInSqMeters;
        string  landType;        // Residential / Agricultural / Commercial
        address owner;
        uint256 marketValue;     // in wei
        string  ipfsCID;         // IPFS content identifier for documents
        LandStatus status;
        uint256 registeredAt;
        uint256 lastUpdatedAt;
    }

    struct TransferRequest {
        uint256 transferId;
        uint256 parcelId;
        address seller;
        address buyer;
        uint256 agreedPrice;     // in wei
        TransferStatus status;
        address approvedBy;      // registrar who approved
        uint256 createdAt;
        uint256 completedAt;
        string  notes;
    }

    // ─── STORAGE ────────────────────────────────────────────────────────────
    uint256 private _parcelIdCounter;
    uint256 private _transferIdCounter;

    mapping(uint256 => LandParcel)       public parcels;
    mapping(uint256 => TransferRequest)  public transfers;
    mapping(address => uint256[])        public ownerParcels;   // owner => parcelIds[]
    mapping(string => bool)              private _surveyExists; // prevent duplicate survey numbers

    // ─── EVENTS ─────────────────────────────────────────────────────────────
    event LandRegistered(
        uint256 indexed parcelId,
        address indexed owner,
        string surveyNumber,
        string district,
        string ipfsCID,
        uint256 timestamp
    );

    event TransferInitiated(
        uint256 indexed transferId,
        uint256 indexed parcelId,
        address indexed seller,
        address buyer,
        uint256 agreedPrice,
        uint256 timestamp
    );

    event TransferApproved(
        uint256 indexed transferId,
        uint256 indexed parcelId,
        address indexed approvedBy,
        uint256 timestamp
    );

    event TransferRejected(
        uint256 indexed transferId,
        uint256 indexed parcelId,
        address indexed rejectedBy,
        string reason,
        uint256 timestamp
    );

    event OwnershipTransferred(
        uint256 indexed transferId,
        uint256 indexed parcelId,
        address indexed previousOwner,
        address newOwner,
        uint256 amount,
        uint256 timestamp
    );

    event RegistrarAdded(address indexed registrar, uint256 timestamp);
    event RegistrarRemoved(address indexed registrar, uint256 timestamp);

    // ─── MODIFIERS ──────────────────────────────────────────────────────────
    modifier onlyAdmin() {
        require(msg.sender == admin, "LandRegistry: caller is not admin");
        _;
    }

    modifier onlyRegistrar() {
        require(isRegistrar[msg.sender] || msg.sender == admin, "LandRegistry: caller is not a registrar");
        _;
    }

    modifier onlyParcelOwner(uint256 parcelId) {
        require(parcels[parcelId].owner == msg.sender, "LandRegistry: caller is not parcel owner");
        _;
    }

    modifier parcelExists(uint256 parcelId) {
        require(parcels[parcelId].registeredAt != 0, "LandRegistry: parcel does not exist");
        _;
    }

    modifier transferExists(uint256 transferId) {
        require(transfers[transferId].createdAt != 0, "LandRegistry: transfer does not exist");
        _;
    }

    // ─── CONSTRUCTOR ────────────────────────────────────────────────────────
    constructor() {
        admin = msg.sender;
        isRegistrar[msg.sender] = true; // deployer is also a registrar
    }

    // ─── ADMIN FUNCTIONS ────────────────────────────────────────────────────

    function addRegistrar(address registrar) external onlyAdmin {
        require(registrar != address(0), "LandRegistry: invalid address");
        isRegistrar[registrar] = true;
        emit RegistrarAdded(registrar, block.timestamp);
    }

    function removeRegistrar(address registrar) external onlyAdmin {
        isRegistrar[registrar] = false;
        emit RegistrarRemoved(registrar, block.timestamp);
    }

    // ─── LAND REGISTRATION ──────────────────────────────────────────────────

    /**
     * @dev Register a new land parcel. Documents must be uploaded to IPFS first.
     * @param surveyNumber  Survey/Khasra number (must be unique per district)
     * @param district      District name
     * @param fullAddress   Full property address
     * @param areaInSqMeters Area in square meters
     * @param landType      Type: Agricultural / Residential / Commercial / Industrial
     * @param marketValue   Market value in wei (1 ETH = 1e18 wei)
     * @param ipfsCID       IPFS Content Identifier for the uploaded documents
     */
    function registerLand(
        string calldata surveyNumber,
        string calldata district,
        string calldata fullAddress,
        uint256 areaInSqMeters,
        string calldata landType,
        uint256 marketValue,
        string calldata ipfsCID
    ) external returns (uint256 parcelId) {
        require(bytes(surveyNumber).length > 0, "LandRegistry: survey number required");
        require(bytes(district).length > 0, "LandRegistry: district required");
        require(bytes(fullAddress).length > 0, "LandRegistry: address required");
        require(areaInSqMeters > 0, "LandRegistry: area must be > 0");
        require(bytes(ipfsCID).length > 0, "LandRegistry: IPFS CID required");

        // Unique key: surveyNumber+district to prevent duplicates
        string memory uniqueKey = string(abi.encodePacked(surveyNumber, "-", district));
        require(!_surveyExists[uniqueKey], "LandRegistry: parcel with this survey number already registered");
        _surveyExists[uniqueKey] = true;

        _parcelIdCounter++;
        parcelId = _parcelIdCounter;

        parcels[parcelId] = LandParcel({
            parcelId:       parcelId,
            surveyNumber:   surveyNumber,
            district:       district,
            fullAddress:    fullAddress,
            areaInSqMeters: areaInSqMeters,
            landType:       landType,
            owner:          msg.sender,
            marketValue:    marketValue,
            ipfsCID:        ipfsCID,
            status:         LandStatus.Active,
            registeredAt:   block.timestamp,
            lastUpdatedAt:  block.timestamp
        });

        ownerParcels[msg.sender].push(parcelId);

        emit LandRegistered(parcelId, msg.sender, surveyNumber, district, ipfsCID, block.timestamp);
    }

    // ─── TRANSFER FUNCTIONS ─────────────────────────────────────────────────

    /**
     * @dev Seller initiates a transfer request. Parcel must be Active.
     */
    function initiateTransfer(
        uint256 parcelId,
        address buyer,
        uint256 agreedPrice,
        string calldata notes
    ) external onlyParcelOwner(parcelId) parcelExists(parcelId) returns (uint256 transferId) {
        require(buyer != address(0) && buyer != msg.sender, "LandRegistry: invalid buyer address");
        require(parcels[parcelId].status == LandStatus.Active, "LandRegistry: parcel is not active");

        parcels[parcelId].status = LandStatus.TransferPending;
        parcels[parcelId].lastUpdatedAt = block.timestamp;

        _transferIdCounter++;
        transferId = _transferIdCounter;

        transfers[transferId] = TransferRequest({
            transferId:  transferId,
            parcelId:    parcelId,
            seller:      msg.sender,
            buyer:       buyer,
            agreedPrice: agreedPrice,
            status:      TransferStatus.PendingRegistrar,
            approvedBy:  address(0),
            createdAt:   block.timestamp,
            completedAt: 0,
            notes:       notes
        });

        emit TransferInitiated(transferId, parcelId, msg.sender, buyer, agreedPrice, block.timestamp);
    }

    /**
     * @dev Government registrar approves the transfer request.
     *      Moves status to PendingBuyer so buyer can confirm.
     */
    function approveTransfer(uint256 transferId)
        external
        onlyRegistrar
        transferExists(transferId)
    {
        TransferRequest storage txReq = transfers[transferId];
        require(txReq.status == TransferStatus.PendingRegistrar, "LandRegistry: not pending registrar approval");

        txReq.status     = TransferStatus.PendingBuyer;
        txReq.approvedBy = msg.sender;

        emit TransferApproved(transferId, txReq.parcelId, msg.sender, block.timestamp);
    }

    /**
     * @dev Government registrar rejects the transfer request.
     *      Parcel returns to Active status.
     */
    function rejectTransfer(uint256 transferId, string calldata reason)
        external
        onlyRegistrar
        transferExists(transferId)
    {
        TransferRequest storage txReq = transfers[transferId];
        require(txReq.status == TransferStatus.PendingRegistrar, "LandRegistry: not pending registrar approval");

        txReq.status      = TransferStatus.Rejected;
        txReq.completedAt = block.timestamp;

        parcels[txReq.parcelId].status        = LandStatus.Active;
        parcels[txReq.parcelId].lastUpdatedAt = block.timestamp;

        emit TransferRejected(transferId, txReq.parcelId, msg.sender, reason, block.timestamp);
    }

    /**
     * @dev Buyer confirms the transfer. This FINALIZES ownership change.
     *      Buyer must send the agreed price in ETH/MATIC with this call.
     *      Payment is forwarded directly to the seller.
     */
    function confirmTransfer(uint256 transferId)
        external
        payable
        transferExists(transferId)
    {
        TransferRequest storage txReq = transfers[transferId];
        require(txReq.buyer == msg.sender, "LandRegistry: caller is not the designated buyer");
        require(txReq.status == TransferStatus.PendingBuyer, "LandRegistry: not pending buyer confirmation");
        require(msg.value == txReq.agreedPrice, "LandRegistry: payment must equal agreed price");

        address previousOwner = parcels[txReq.parcelId].owner;

        // Update ownership
        parcels[txReq.parcelId].owner         = msg.sender;
        parcels[txReq.parcelId].status        = LandStatus.Active;
        parcels[txReq.parcelId].lastUpdatedAt = block.timestamp;

        // Update transfer record
        txReq.status      = TransferStatus.Completed;
        txReq.completedAt = block.timestamp;

        // Update ownership index
        ownerParcels[msg.sender].push(txReq.parcelId);
        _removeParcelfromOwner(previousOwner, txReq.parcelId);

        // Forward payment to seller
        (bool sent, ) = payable(txReq.seller).call{value: msg.value}("");
        require(sent, "LandRegistry: payment transfer to seller failed");

        emit OwnershipTransferred(
            transferId,
            txReq.parcelId,
            previousOwner,
            msg.sender,
            msg.value,
            block.timestamp
        );
    }

    /**
     * @dev Seller can cancel a pending transfer (before registrar approves).
     */
    function cancelTransfer(uint256 transferId)
        external
        transferExists(transferId)
    {
        TransferRequest storage txReq = transfers[transferId];
        require(txReq.seller == msg.sender, "LandRegistry: caller is not the seller");
        require(txReq.status == TransferStatus.PendingRegistrar, "LandRegistry: can only cancel before registrar approval");

        txReq.status      = TransferStatus.Rejected;
        txReq.completedAt = block.timestamp;

        parcels[txReq.parcelId].status        = LandStatus.Active;
        parcels[txReq.parcelId].lastUpdatedAt = block.timestamp;
    }

    // ─── UPDATE FUNCTIONS ───────────────────────────────────────────────────

    /**
     * @dev Update IPFS CID (e.g. when new documents are added).
     */
    function updateIPFSCID(uint256 parcelId, string calldata newCID)
        external
        onlyParcelOwner(parcelId)
        parcelExists(parcelId)
    {
        require(bytes(newCID).length > 0, "LandRegistry: CID required");
        parcels[parcelId].ipfsCID       = newCID;
        parcels[parcelId].lastUpdatedAt = block.timestamp;
    }

    /**
     * @dev Update market value.
     */
    function updateMarketValue(uint256 parcelId, uint256 newValue)
        external
        onlyParcelOwner(parcelId)
        parcelExists(parcelId)
    {
        parcels[parcelId].marketValue   = newValue;
        parcels[parcelId].lastUpdatedAt = block.timestamp;
    }

    // ─── READ FUNCTIONS ─────────────────────────────────────────────────────

    function getParcel(uint256 parcelId) external view returns (LandParcel memory) {
        return parcels[parcelId];
    }

    function getTransfer(uint256 transferId) external view returns (TransferRequest memory) {
        return transfers[transferId];
    }

    function getOwnerParcels(address owner) external view returns (uint256[] memory) {
        return ownerParcels[owner];
    }

    function getTotalParcels() external view returns (uint256) {
        return _parcelIdCounter;
    }

    function getTotalTransfers() external view returns (uint256) {
        return _transferIdCounter;
    }

    // ─── INTERNAL ───────────────────────────────────────────────────────────

    function _removeParcelfromOwner(address owner, uint256 parcelId) internal {
        uint256[] storage arr = ownerParcels[owner];
        for (uint256 i = 0; i < arr.length; i++) {
            if (arr[i] == parcelId) {
                arr[i] = arr[arr.length - 1];
                arr.pop();
                break;
            }
        }
    }
}
