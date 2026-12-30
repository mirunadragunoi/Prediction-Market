// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC1155Holder} from "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";

// un user obisnuit, pana cand il armez cu un apel
// apelul il trimite cand primeste eth sau tokenuri, adica in mijlocul functiei din piata
contract ReentrancyAttacker is ERC1155Holder {
    address internal immutable target;
    bytes internal payload;
    bool internal swallow;

    // eroarea cu care piata a oprit reintrarea
    bytes4 public blockedWith;
    bool public reentered;

    constructor(address _target) {
        target = _target;
    }

    // _swallow = nu dau revert daca atacul nu merge, ca sa pot citi eroarea dupa
    function arm(bytes calldata _payload, bool _swallow) external {
        payload = _payload;
        swallow = _swallow;
    }

    function execute(bytes calldata data) external payable {
        (bool ok, bytes memory result) = target.call{value: msg.value}(data);
        if (!ok) _bubble(result);
    }

    receive() external payable {
        _attack();
    }

    function onERC1155Received(address from, address to, uint256 id, uint256 value, bytes memory data)
        public
        override
        returns (bytes4)
    {
        _attack();
        return super.onERC1155Received(from, to, id, value, data);
    }

    function _attack() internal {
        if (payload.length == 0) return;
        bytes memory data = payload;
        // o singura data, altfel as intra in bucla daca piata nu ar fi protejata
        delete payload;
        (bool ok, bytes memory result) = target.call(data);
        if (ok) reentered = true;
        else if (swallow) blockedWith = bytes4(result);
        else _bubble(result);
    }

    function _bubble(bytes memory result) private pure {
        assembly ("memory-safe") {
            revert(add(result, 32), mload(result))
        }
    }
}
