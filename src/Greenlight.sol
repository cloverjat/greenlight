// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

/// @title Greenlight: stablecoin payouts for creator campaigns
/// @notice AI screens entries and creators can appeal. The brand picks winners, or,
///         if it chose a managed campaign, the platform's moderators can pick too.
///         No function lets the platform withdraw a prize pool.
contract Greenlight {
    enum Status { None, Pending, Passed, Rejected, Appealed, Paid }

    struct Campaign {
        address brand;
        uint64 submitBy;
        uint64 decideBy;
        uint256 pool;        // prize money not yet paid
        uint256 feeReserve;  // platform fee not yet earned
        uint256 passedUnpaid;
        uint256 share;       // equal split, fixed at the first claim
        uint256 feeBps;
        bool managed;        // brand hired the platform's moderators
        uint256 maxEntries;
        uint256 entryCount;
        string rules;
    }

    struct Entry {
        Status status;
        string postUrl;
        string note;         // AI reason, or the creator's appeal
    }

    // Fees apply only to money actually paid to creators
    uint256 public constant SELF_SERVE_BPS = 0;   // no commission
    uint256 public constant MANAGED_BPS = 1500;   // 15%

    IERC20 public immutable token;
    address public immutable platform; // receives fees
    address public immutable checker;  // wallet used by the AI screening service
    uint256 public immutable setupFee; // charged for every block of 500 entries
    uint256 public constant ENTRIES_PER_BLOCK = 500;

    uint256 public campaignCount;
    mapping(address => bool) public isModerator;
    mapping(uint256 => Campaign) public campaigns;
    mapping(uint256 => mapping(address => Entry)) public entries;

    event CampaignCreated(uint256 indexed id, address indexed brand, uint256 pool, uint64 submitBy, uint64 decideBy, string rules);
    event Submitted(uint256 indexed id, address indexed creator, string postUrl);
    event Screened(uint256 indexed id, address indexed creator, bool passed, string reason);
    event Appealed(uint256 indexed id, address indexed creator, string note);
    event Paid(uint256 indexed id, address indexed creator, uint256 amount, bool byDeadlineSplit);
    event ModeratorSet(address indexed moderator, bool active);
    event Approved(uint256 indexed id, address indexed approver, uint256 winners);
    event Refunded(uint256 indexed id, uint256 amount);

    constructor(IERC20 _token, address _platform, address _checker, uint256 _setupFee) {
        require(address(_token) != address(0) && _platform != address(0) && _checker != address(0), "zero address");
        token = _token;
        platform = _platform;
        checker = _checker;
        setupFee = _setupFee;
    }

    function setModerator(address moderator, bool active) external {
        require(msg.sender == platform, "not platform");
        isModerator[moderator] = active;
        emit ModeratorSet(moderator, active);
    }

    /// @notice Locks the prize pool plus the fee (none, or 15% if managed), and pays the screening fee.
    function createCampaign(uint256 pool, uint64 submitBy, uint64 decideBy, bool managed, uint256 maxEntries, string calldata rules)
        external returns (uint256 id)
    {
        require(pool > 0, "empty pool");
        require(maxEntries > 0, "no entries");
        require(submitBy > block.timestamp && decideBy > submitBy, "bad deadlines");
        uint256 feeBps = managed ? MANAGED_BPS : SELF_SERVE_BPS;
        uint256 fee = pool * feeBps / 10_000;
        id = ++campaignCount;
        Campaign storage c = campaigns[id];
        c.brand = msg.sender;
        c.submitBy = submitBy;
        c.decideBy = decideBy;
        c.pool = pool;
        c.feeReserve = fee;
        c.feeBps = feeBps;
        c.managed = managed;
        c.maxEntries = maxEntries;
        c.rules = rules;
        emit CampaignCreated(id, msg.sender, pool, submitBy, decideBy, rules);
        require(token.transferFrom(msg.sender, address(this), pool + fee), "transfer failed");
        uint256 screening = screeningFee(maxEntries);
        if (screening > 0) require(token.transferFrom(msg.sender, platform, screening), "transfer failed");
    }

    function screeningFee(uint256 maxEntries) public view returns (uint256) {
        return setupFee * ((maxEntries + ENTRIES_PER_BLOCK - 1) / ENTRIES_PER_BLOCK);
    }

    /// @notice One entry per wallet.
    function submit(uint256 id, string calldata postUrl) external {
        Campaign storage c = campaigns[id];
        require(block.timestamp <= c.submitBy && c.brand != address(0), "closed");
        require(msg.sender != c.brand && !isModerator[msg.sender], "not allowed to enter");
        Entry storage e = entries[id][msg.sender];
        require(e.status == Status.None, "already entered");
        require(c.entryCount < c.maxEntries, "contest full");
        c.entryCount++;
        e.status = Status.Pending;
        e.postUrl = postUrl;
        emit Submitted(id, msg.sender, postUrl);
    }

    /// @notice The AI screener records pass or reject, once per entry. It cannot move money.
    function screen(uint256 id, address creator, bool passed, string calldata reason) external {
        require(msg.sender == checker, "not checker");
        Campaign storage c = campaigns[id];
        require(block.timestamp <= c.decideBy, "too late");
        Entry storage e = entries[id][creator];
        require(e.status == Status.Pending, "not pending");
        e.status = passed ? Status.Passed : Status.Rejected;
        e.note = reason;
        if (passed) c.passedUnpaid++;
        emit Screened(id, creator, passed, reason);
    }

    function appeal(uint256 id, string calldata note) external {
        require(block.timestamp <= campaigns[id].decideBy, "too late");
        Entry storage e = entries[id][msg.sender];
        require(e.status == Status.Rejected, "not rejected");
        e.status = Status.Appealed;
        e.note = note;
        emit Appealed(id, msg.sender, note);
    }

    /// @notice The brand (or a moderator, if managed) picks winners from passed or appealed entries. Paid in one transaction.
    function approve(uint256 id, address[] calldata winners, uint256[] calldata amounts) external {
        Campaign storage c = campaigns[id];
        require(msg.sender == c.brand || (c.managed && isModerator[msg.sender]), "not approver");
        require(block.timestamp <= c.decideBy, "too late");
        require(winners.length == amounts.length, "length mismatch");
        emit Approved(id, msg.sender, winners.length);
        for (uint256 i; i < winners.length; i++) {
            Entry storage e = entries[id][winners[i]];
            require(e.status == Status.Passed || e.status == Status.Appealed, "not eligible");
            require(amounts[i] > 0, "zero amount");
            if (e.status == Status.Passed) c.passedUnpaid--;
            e.status = Status.Paid;
            _pay(id, c, winners[i], amounts[i], false);
        }
    }

    /// @notice If nobody approves by the deadline, unpaid AI passes split what is left.
    function claim(uint256 id) external {
        Campaign storage c = campaigns[id];
        require(block.timestamp > c.decideBy, "brand still deciding");
        Entry storage e = entries[id][msg.sender];
        require(e.status == Status.Passed, "not eligible");
        if (c.share == 0) c.share = c.pool / c.passedUnpaid;
        require(c.share > 0, "nothing to claim");
        e.status = Status.Paid;
        c.passedUnpaid--;
        _pay(id, c, msg.sender, c.share, true);
    }

    /// @notice Returns leftovers to the brand once no passed creator is waiting.
    function refund(uint256 id) external {
        Campaign storage c = campaigns[id];
        require(msg.sender == c.brand, "not brand");
        require(block.timestamp > c.decideBy, "too early");
        require(c.passedUnpaid == 0, "creators still owed");
        uint256 amount = c.pool + c.feeReserve;
        require(amount > 0, "nothing left");
        c.pool = 0;
        c.feeReserve = 0;
        emit Refunded(id, amount);
        require(token.transfer(msg.sender, amount), "transfer failed");
    }

    function _pay(uint256 id, Campaign storage c, address to, uint256 amount, bool split) private {
        require(amount <= c.pool, "exceeds pool");
        uint256 fee = amount * c.feeBps / 10_000;
        c.pool -= amount;
        c.feeReserve -= fee;
        emit Paid(id, to, amount, split);
        require(token.transfer(to, amount), "transfer failed");
        if (fee > 0) require(token.transfer(platform, fee), "transfer failed");
    }
}
