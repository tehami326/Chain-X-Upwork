// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";

contract ChainXUpwork {
    error PaymentMustMatchAmount();
    error JobIsNotOpen();
    error ClientCannotAcceptJob();
    error DeadlineMustBeInFuture();
    error YouAreNotClient();
    error NewDeadlineMustBeLater();
    error YourAreNotTheFreelancer();
    error JobIsNotInProgress();
    error JobIsNotSubmitted();
    error PaymentFailed();
    error WorkIsNotSubmittedYet();
    error WaitForClientToApprove();
    error JobCannotBeCancelled();
    error YouCannotRate();
    error JobIsNotCompleted();
    error JobAlreadyRated();
    error InvalidRating();
    error JobAlreadyAccepted();
    error NoNewPaymentSent();
    error RefundFailed();
    error UnexpectedToken();
    error MismatchedArrayLengths();
    error NotDAOMember();
    error AlreadyVoted();
    error DeadlinePassedForProposal();

    enum JobStatus {
        Open,
        Inprogress,
        Submitted,
        Completed,
        Cancelled
    }

    address public constant NATIVE_TOKEN = address(0);

    struct Job {
        string description;
        uint256 deadlineTimestamp;
        uint256 payment;
        address tokenAddress;
        address client;
        address freelancer;
        JobStatus status;
    }
    struct Proposal {
        string description;
        uint256 payment;
        uint256 jobId;
        address tokenAddress;
        uint256 votesFor;
        uint256 votesAgainst;
        address proposer;
        uint256 deadline;
        bool executed;
    }

    uint256 public jobCount;
    mapping(uint256 => Job) public jobs;
    mapping(uint256 => string) private jobSubmissions;
    mapping(uint256 => uint256) private jobSubmittedAt;
    mapping(uint256 => uint256) private jobAcceptedAt;
    mapping(address => uint8) public freelancersStrikes;
    mapping(address => uint256) public totalRatings;
    mapping(address => uint256) public ratingCount;
    mapping(uint256 => bool) public JobRated;
    mapping(address => bool) public isDAOMember;
    mapping(uint256 => mapping(address => bool)) public hasVoted;

    mapping(uint256 => Proposal) public proposals;
    uint256 public proposalCount;

    event JobPosted(
        uint256 indexed jobId,
        address indexed client,
        string description,
        uint256 deadlineTimestamp,
        uint256 payment,
        address tokenAddress
    );

    event JobAccepted(uint256 indexed jobId, address indexed freelancer);
    event DeadlineUpdated(uint256 indexed jobId, uint256 newDeadlineTimestamp);
    event WorkSubmitted(
        uint256 indexed jobId,
        address indexed freelancer,
        string submissionLink
    );
    event WorkApproved(
        uint256 indexed jobId,
        address indexed client,
        address indexed freelancer,
        uint256 amount
    );
    event WorkAutoApproved(uint256 indexed jobId, address indexed freelancer);
    event JobCancelled(uint256 indexed jobId, address indexed client);
    event FreelancerCancelled(
        uint256 indexed jobId,
        address indexed freelancer
    );
    event LateCancellation(uint256 indexed jobId, address indexed freelancer);
    event JobDescriptionUpdated(uint256 indexed jobId, string newDescription);
    event JobPaymentUpdated(uint256 indexed jobId, uint256 newPayment);
    event NewDAOMember(address indexed member);
    event ProposalExecuted(
        uint256 proposalId,
        uint256 jobId,
        uint256 newPayment,
        address newTokenAddress
    );

    function getJobToken(uint256 jobId) public view returns (address) {
        return jobs[jobId].tokenAddress;
    }

    function getTokenSymbol(uint256 jobId) public view returns (string memory) {
        address token = jobs[jobId].tokenAddress;
        if (token == NATIVE_TOKEN) {
            return "ETH";
        }
        try IERC20Metadata(token).symbol() returns (string memory symbol) {
            return symbol;
        } catch {
            return "UNKNOWN";
        }
    }

    function postJob(
        string memory description,
        uint256 payment,
        uint256 deadlineTimestamp,
        address tokenAddress
    ) public payable {
        if (deadlineTimestamp <= block.timestamp) {
            revert DeadlineMustBeInFuture();
        }

        if (tokenAddress == NATIVE_TOKEN) {
            if (msg.value != payment) revert PaymentMustMatchAmount();
        } else {
            bool success = IERC20(tokenAddress).transferFrom(
                msg.sender,
                address(this),
                payment
            );
            if (!success) revert PaymentFailed();
        }

        jobs[jobCount] = Job({
            description: description,
            deadlineTimestamp: deadlineTimestamp,
            payment: payment,
            tokenAddress: tokenAddress,
            client: msg.sender,
            freelancer: address(0),
            status: JobStatus.Open
        });
        uint256 jobId = jobCount;
        jobCount++;
        emit JobPosted(
            jobId,
            msg.sender,
            description,
            deadlineTimestamp,
            payment,
            tokenAddress
        );
    }

    function acceptJob(uint256 jobId, address expectedToken) public {
        Job storage job = jobs[jobId];
        if (job.status != JobStatus.Open) revert JobIsNotOpen();
        if (msg.sender == job.client) revert ClientCannotAcceptJob();
        if (expectedToken != job.tokenAddress) revert UnexpectedToken();

        job.freelancer = msg.sender;
        job.status = JobStatus.Inprogress;
        jobAcceptedAt[jobId] = block.timestamp;

        emit JobAccepted(jobId, msg.sender);
    }

    function submitWork(uint256 jobId, string memory submissionLink) public {
        Job storage job = jobs[jobId];
        if (msg.sender != job.freelancer) revert YourAreNotTheFreelancer();
        if (job.status != JobStatus.Inprogress) revert JobIsNotInProgress();

        jobSubmissions[jobId] = submissionLink;
        jobSubmittedAt[jobId] = block.timestamp;
        job.status = JobStatus.Submitted;

        emit WorkSubmitted(jobId, msg.sender, submissionLink);
    }

    function batchSubmitWork(
        uint256[] memory jobIds,
        string[] memory submissions
    ) public {
        if (jobIds.length != submissions.length)
            revert MismatchedArrayLengths();

        for (uint256 i = 0; i < jobIds.length; i++) {
            Job storage job = jobs[jobIds[i]];
            if (msg.sender != job.freelancer) revert YourAreNotTheFreelancer();
            if (job.status != JobStatus.Inprogress) revert JobIsNotInProgress();

            jobSubmissions[jobIds[i]] = submissions[i];
            jobSubmittedAt[jobIds[i]] = block.timestamp;
            job.status = JobStatus.Submitted;

            emit WorkSubmitted(jobIds[i], msg.sender, submissions[i]);
        }
    }

    function approveWork(uint256 jobId) public {
        Job storage job = jobs[jobId];
        if (msg.sender != job.client) revert YouAreNotClient();
        if (job.status != JobStatus.Submitted) revert JobIsNotSubmitted();

        job.status = JobStatus.Completed;
        _payFreelancer(job);

        _addDAOMember(job.client);

        emit WorkApproved(jobId, msg.sender, job.freelancer, job.payment);
    }

    function batchApprove(uint256[] calldata jobIds) public {
        for (uint256 i = 0; i < jobIds.length; i++) {
            Job storage job = jobs[jobIds[i]];
            if (msg.sender != job.client) revert YouAreNotClient();
            if (job.status != JobStatus.Submitted) revert JobIsNotSubmitted();

            job.status = JobStatus.Completed;
            _payFreelancer(job);

            _addDAOMember(job.client);

            emit WorkApproved(
                jobIds[i],
                job.client,
                job.freelancer,
                job.payment
            );
        }
    }

    function autoApproveWork(uint256 jobId) public {
        Job storage job = jobs[jobId];
        if (job.status != JobStatus.Submitted) revert WorkIsNotSubmittedYet();
        if (block.timestamp < jobSubmittedAt[jobId] + 7 days)
            revert WaitForClientToApprove();

        job.status = JobStatus.Completed;
        _payFreelancer(job);

        _addDAOMember(job.client);

        emit WorkAutoApproved(jobId, job.freelancer);
    }

    function cancelJob(uint256 jobId) public {
        Job storage job = jobs[jobId];
        if (msg.sender != job.client) revert YouAreNotClient();
        if (job.status != JobStatus.Open) revert JobCannotBeCancelled();

        job.status = JobStatus.Cancelled;
        _refundClient(job);
        emit JobCancelled(jobId, msg.sender);
    }

    function cancelByFreelancer(uint256 jobId) public {
        Job storage job = jobs[jobId];
        if (msg.sender != job.freelancer) revert YourAreNotTheFreelancer();
        if (job.status != JobStatus.Inprogress) revert JobIsNotInProgress();

        bool isLate = block.timestamp > jobAcceptedAt[jobId] + 24 hours;
        job.freelancer = address(0);
        job.status = JobStatus.Open;
        delete jobAcceptedAt[jobId];

        if (isLate) {
            freelancersStrikes[msg.sender]++;
            emit LateCancellation(jobId, msg.sender);
        } else {
            emit FreelancerCancelled(jobId, msg.sender);
        }
    }

    function rateFreelancer(
        uint256 jobId,
        address freelancer,
        uint8 rating
    ) public {
        Job storage job = jobs[jobId];
        if (msg.sender != job.client) revert YouCannotRate();
        if (job.status != JobStatus.Completed) revert JobIsNotCompleted();
        if (JobRated[jobId]) revert JobAlreadyRated();
        if (rating > 5) revert InvalidRating();

        totalRatings[freelancer] += rating;
        ratingCount[freelancer] += 1;
        JobRated[jobId] = true;
    }

    function getFreelancerRating(
        address freelancer
    ) public view returns (uint256) {
        if (ratingCount[freelancer] == 0) return 0;
        return totalRatings[freelancer] / ratingCount[freelancer];
    }

    function updateJobDescription(
        uint256 jobId,
        string calldata newDescription
    ) public {
        Job storage job = jobs[jobId];
        if (msg.sender != job.client) revert YouAreNotClient();
        if (job.status != JobStatus.Open) revert JobAlreadyAccepted();

        job.description = newDescription;
        emit JobDescriptionUpdated(jobId, newDescription);
    }

    function updateJobPayment(
        uint256 jobId,
        uint256 newPayment,
        address tokenAddress
    ) public payable {
        Job storage job = jobs[jobId];
        if (msg.sender != job.client) revert YouAreNotClient();
        if (job.status != JobStatus.Open) revert JobIsNotOpen();
        if (newPayment == 0) revert NoNewPaymentSent();

        _refundClient(job);

        if (tokenAddress == NATIVE_TOKEN) {
            if (msg.value != newPayment) revert PaymentMustMatchAmount();
        } else {
            bool success = IERC20(tokenAddress).transferFrom(
                msg.sender,
                address(this),
                newPayment
            );
            if (!success) revert PaymentFailed();
        }

        job.payment = newPayment;
        job.tokenAddress = tokenAddress;

        emit JobPaymentUpdated(jobId, newPayment);
    }

    function _payFreelancer(Job storage job) internal {
        if (job.tokenAddress == NATIVE_TOKEN) {
            (bool sent, ) = job.freelancer.call{value: job.payment}("");
            if (!sent) revert PaymentFailed();
        } else {
            bool success = IERC20(job.tokenAddress).transfer(
                job.freelancer,
                job.payment
            );
            if (!success) revert PaymentFailed();
        }
    }

    function _refundClient(Job storage job) internal {
        if (job.tokenAddress == NATIVE_TOKEN) {
            (bool sent, ) = job.client.call{value: job.payment}("");
            if (!sent) revert RefundFailed();
        } else {
            bool success = IERC20(job.tokenAddress).transfer(
                job.client,
                job.payment
            );
            if (!success) revert RefundFailed();
        }
    }

    function _addDAOMember(address user) internal {
        if (!isDAOMember[user]) {
            isDAOMember[user] = true;
            emit NewDAOMember(user);
        }
    }

    function checkMembership(address user) public view returns (bool) {
        return isDAOMember[user];
    }

    function createProposal(
        string memory description,
        uint256 jobId,
        uint256 payment,
        address tokenAddress
    ) public {
        if (!isDAOMember[msg.sender]) {
            revert NotDAOMember();
        }
        uint256 deadline = block.timestamp + 3 days;

        proposals[proposalCount] = Proposal({
            description: description,
            payment: payment,
            jobId: jobId,
            tokenAddress: tokenAddress,
            votesFor: 0,
            votesAgainst: 0,
            proposer: msg.sender,
            deadline: deadline,
            executed: false
        });

        proposalCount++;
    }

    function voteOnProposal(uint256 proposalId, bool support) public {
        if (!isDAOMember[msg.sender]) {
            revert NotDAOMember();
        }
        if (hasVoted[proposalId][msg.sender]) {
            revert AlreadyVoted();
        }

        Proposal storage proposal = proposals[proposalId];

        if (block.timestamp > proposal.deadline) {
            revert DeadlinePassedForProposal();
        }

        if (support) {
            proposal.votesFor += 1;
        } else {
            proposal.votesAgainst += 1;
        }

        hasVoted[proposalId][msg.sender] = true;
    }

    function executeProposal(uint256 proposalId) public {
        Proposal storage proposal = proposals[proposalId];

        if (proposal.executed) {
            revert("Proposal already executed");
        }
        if (block.timestamp <= proposal.deadline) {
            revert("Voting period not over");
        }
        if (proposal.votesFor <= proposal.votesAgainst) {
            revert("Proposal did not pass");
        }

        proposal.executed = true;

        Job storage job = jobs[proposal.jobId];
        job.payment = proposal.payment;
        job.tokenAddress = proposal.tokenAddress;

        emit ProposalExecuted(
            proposalId,
            proposal.jobId,
            proposal.payment,
            proposal.tokenAddress
        );
    }
}
