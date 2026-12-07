// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import "../src/Greenlight.sol";

interface Vm { function prank(address) external; function warp(uint256) external; function expectRevert(bytes calldata) external; }

contract MockUSD {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    function mint(address to, uint256 a) external { balanceOf[to] += a; }
    function approve(address s, uint256 a) external returns (bool) { allowance[msg.sender][s] = a; return true; }
    function transfer(address to, uint256 a) external returns (bool) { balanceOf[msg.sender] -= a; balanceOf[to] += a; return true; }
    function transferFrom(address f, address to, uint256 a) external returns (bool) {
        allowance[f][msg.sender] -= a; balanceOf[f] -= a; balanceOf[to] += a; return true;
    }
}

contract GreenlightTest {
    Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    MockUSD usd; Greenlight g;
    address brand = address(0xB); address platform = address(0xF); address checker = address(0xC);
    address a = address(0x1); address b = address(0x2); address d = address(0x3);
    uint256 id;
    uint256 constant U = 1e6;

    function setUp() public {
        usd = new MockUSD();
        g = new Greenlight(IERC20(address(usd)), platform, checker, 5 * U);
        usd.mint(brand, 110 * U);
        vm.prank(brand); usd.approve(address(g), type(uint256).max);
        vm.prank(brand); id = g.createCampaign(100 * U, uint64(block.timestamp + 1 days), uint64(block.timestamp + 3 days), false, 500, "tag us");
    }

    function _enter(address who, bool pass) internal {
        vm.prank(who); g.submit(id, "https://x.com/p/status/1");
        vm.prank(checker); g.screen(id, who, pass, "reason");
    }

    function _approve(address who, uint256 amt) internal {
        address[] memory w = new address[](1); uint256[] memory m = new uint256[](1);
        w[0] = who; m[0] = amt;
        vm.prank(brand); g.approve(id, w, m);
    }

    function testBrandPaysWinnersAndFee() public {
        _enter(a, true); _approve(a, 60 * U);
        require(usd.balanceOf(a) == 60 * U, "creator");
        require(usd.balanceOf(platform) == 5 * U, "fees");
    }

    function testAppealCanBeApproved() public {
        _enter(a, false);
        vm.prank(a); g.appeal(id, "I did tag you");
        _approve(a, 10 * U);
        require(usd.balanceOf(a) == 10 * U);
    }

    function testRejectedCannotBePaid() public {
        _enter(a, false);
        address[] memory w = new address[](1); uint256[] memory m = new uint256[](1); w[0] = a; m[0] = U;
        vm.expectRevert("not eligible");
        vm.prank(brand); g.approve(id, w, m);
    }

    function testNoDoublePay() public {
        _enter(a, true); _approve(a, 10 * U);
        address[] memory w = new address[](1); uint256[] memory m = new uint256[](1); w[0] = a; m[0] = U;
        vm.expectRevert("not eligible");
        vm.prank(brand); g.approve(id, w, m);
    }

    function testCheckerCannotApprove() public {
        _enter(a, true);
        address[] memory w = new address[](1); uint256[] memory m = new uint256[](1); w[0] = a; m[0] = U;
        vm.expectRevert("not approver");
        vm.prank(checker); g.approve(id, w, m);
    }

    function testSilentBrandMeansSplit() public {
        _enter(a, true); _enter(b, true); _enter(d, false);
        vm.warp(block.timestamp + 4 days);
        vm.expectRevert("creators still owed");
        vm.prank(brand); g.refund(id);
        vm.prank(a); g.claim(id);
        vm.prank(b); g.claim(id);
        require(usd.balanceOf(a) == 50 * U && usd.balanceOf(b) == 50 * U, "split");
        require(usd.balanceOf(address(g)) == 0, "drained");
    }

    function testRefundWhenNobodyPassed() public {
        _enter(a, false);
        vm.warp(block.timestamp + 4 days);
        vm.prank(brand); g.refund(id);
        require(usd.balanceOf(brand) == 105 * U);
    }

    function testNoEarlyClaim() public {
        _enter(a, true);
        vm.expectRevert("brand still deciding");
        vm.prank(a); g.claim(id);
    }

    function _managed() internal returns (address mod) {
        mod = address(0x77);
        vm.prank(platform); g.setModerator(mod, true);
        usd.mint(brand, 120 * U);
        vm.prank(brand); id = g.createCampaign(100 * U, uint64(block.timestamp + 1 days), uint64(block.timestamp + 3 days), true, 500, "tag us");
    }

    function testModeratorApprovesManagedAt15Percent() public {
        address mod = _managed();
        _enter(a, true);
        uint256 before = usd.balanceOf(platform);
        address[] memory w = new address[](1); uint256[] memory m = new uint256[](1); w[0] = a; m[0] = 100 * U;
        vm.prank(mod); g.approve(id, w, m);
        require(usd.balanceOf(a) == 100 * U && usd.balanceOf(platform) - before == 15 * U);
    }

    function testModeratorBlockedOnSelfServe() public {
        vm.prank(platform); g.setModerator(address(0x77), true);
        _enter(a, true);
        address[] memory w = new address[](1); uint256[] memory m = new uint256[](1); w[0] = a; m[0] = U;
        vm.expectRevert("not approver");
        vm.prank(address(0x77)); g.approve(id, w, m);
    }

    function testOnlyPlatformAddsModerators() public {
        vm.expectRevert("not platform");
        vm.prank(brand); g.setModerator(a, true);
    }

    function testScreeningFeeScalesWithEntries() public view {
        require(g.screeningFee(500) == 5 * U && g.screeningFee(501) == 10 * U && g.screeningFee(5000) == 50 * U);
    }

    function testContestFull() public {
        usd.mint(brand, 200 * U);
        vm.prank(brand); id = g.createCampaign(100 * U, uint64(block.timestamp + 1 days), uint64(block.timestamp + 3 days), false, 1, "tag us");
        _enter(a, true);
        vm.expectRevert("contest full");
        vm.prank(b); g.submit(id, "u");
    }
}
