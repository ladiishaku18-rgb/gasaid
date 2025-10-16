# GasAid - Smart Gas Subsidy Distribution System

GasAid is a blockchain-based smart contract system designed for transparent and efficient distribution of gas subsidies directly to consumers. Built on the Stacks blockchain using Clarity smart contracts, GasAid provides a secure, auditable, and fraud-resistant platform for managing government or organizational gas subsidy programs.

## 🎯 Project Overview

The GasAid system addresses the challenges of traditional gas subsidy distribution by leveraging blockchain technology to ensure:

- **Transparency**: All transactions and subsidy distributions are recorded on-chain
- **Direct Distribution**: Eliminates intermediaries and reduces corruption risks
- **Fraud Prevention**: Built-in verification mechanisms and spending limits
- **Real-time Tracking**: Monitor subsidy usage and remaining balances
- **Efficient Management**: Automated processes for registration, verification, and distribution

## 🏗️ System Architecture

GasAid consists of two main smart contracts:

### 1. Gas Subsidy Registry (`gas-subsidy-registry.clar`)
- **Beneficiary Management**: Registration, verification, and profile management
- **Eligibility Verification**: Income-based qualification system
- **Subsidy Allocation**: Monthly subsidy amount determination and distribution
- **Balance Tracking**: Monitor individual and total subsidy balances
- **Administrative Controls**: Contract owner management and system parameters

### 2. Gas Payment Processor (`gas-payment-processor.clar`)
- **Voucher Management**: Generate, validate, and redeem gas purchase vouchers
- **Payment Processing**: Handle gas station transactions and subsidy deductions
- **Transaction Validation**: Ensure legitimate gas purchases and prevent fraud
- **Usage Analytics**: Track spending patterns and consumption data
- **Merchant Integration**: Gas station registration and transaction processing

## 🔧 Core Features

### For Beneficiaries:
- **Simple Registration**: Easy onboarding with basic identity verification
- **Monthly Subsidies**: Automated allocation of gas purchase credits
- **Mobile-Friendly**: Generate QR codes for gas station transactions
- **Balance Tracking**: Real-time visibility of available subsidy balance
- **Transaction History**: Complete record of all gas purchases

### For Gas Stations:
- **Merchant Registration**: Join the network as an authorized gas retailer
- **Instant Verification**: Real-time voucher validation at point of sale
- **Automated Settlement**: Direct payment processing from subsidy pool
- **Transaction Reporting**: Comprehensive sales and subsidy data

### For Administrators:
- **System Management**: Configure subsidy amounts, eligibility criteria
- **Real-time Monitoring**: Track program performance and utilization
- **Fraud Detection**: Identify suspicious patterns and transactions
- **Financial Reporting**: Generate comprehensive program reports

## 💡 Key Benefits

1. **Elimination of Corruption**: Direct blockchain-based distribution removes intermediaries
2. **Reduced Administrative Costs**: Automated processes minimize manual overhead
3. **Improved Targeting**: Income-based eligibility ensures benefits reach intended recipients
4. **Enhanced Transparency**: Public blockchain records enable community oversight
5. **Fraud Prevention**: Built-in controls prevent duplicate claims and misuse
6. **Real-time Operations**: Instant verification and processing of transactions

## 🚀 Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing
- Basic understanding of Clarity smart contracts

### Installation & Testing

```bash
# Clone and setup the project
cd gasaid

# Check contract syntax
clarinet check

# Run tests
clarinet test

# Start local development environment
clarinet integrate
```

### Contract Deployment

```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet (production)
clarinet deploy --mainnet
```

## 📋 Contract Functions

### Gas Subsidy Registry Contract

#### Public Functions:
- `register-beneficiary`: Register new subsidy recipients
- `update-profile`: Update beneficiary information
- `verify-eligibility`: Admin function to approve beneficiaries
- `allocate-monthly-subsidy`: Distribute monthly subsidy amounts
- `check-balance`: View current subsidy balance
- `deduct-balance`: Process subsidy deductions (called by payment processor)

#### Read-Only Functions:
- `get-beneficiary-info`: Retrieve beneficiary profile data
- `get-total-allocated`: Check total subsidies allocated
- `is-eligible`: Check beneficiary eligibility status
- `get-system-stats`: View overall system statistics

### Gas Payment Processor Contract

#### Public Functions:
- `register-merchant`: Add new gas stations to the network
- `generate-voucher`: Create gas purchase vouchers
- `validate-voucher`: Verify voucher authenticity
- `process-payment`: Complete gas purchase transactions
- `redeem-voucher`: Finalize voucher redemption

#### Read-Only Functions:
- `get-voucher-details`: View voucher information
- `get-merchant-info`: Retrieve gas station data
- `get-transaction-history`: View payment records
- `calculate-subsidy-amount`: Determine applicable subsidy

## 🔒 Security Features

- **Access Control**: Role-based permissions for different user types
- **Input Validation**: Comprehensive checks on all user inputs
- **Balance Verification**: Prevent overspending and negative balances
- **Merchant Verification**: Only approved gas stations can process payments
- **Rate Limiting**: Prevent abuse through transaction frequency limits
- **Audit Trail**: Complete transaction history for transparency

## 📊 Usage Examples

### Registering a Beneficiary
```clarity
(contract-call? .gas-subsidy-registry register-beneficiary 
  "John Doe" 
  u25000 ;; Annual income in cents
  "ID123456")
```

### Processing a Gas Purchase
```clarity
(contract-call? .gas-payment-processor process-payment 
  voucher-id 
  u5000 ;; Purchase amount in cents
  merchant-id)
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Run `clarinet check` to ensure code quality
6. Submit a pull request

## 📄 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 🆘 Support

For technical support or questions about the GasAid system:
- Create an issue in the GitHub repository
- Contact the development team
- Review the documentation and code comments

## 🔮 Future Enhancements

- Integration with existing government databases
- Mobile application for beneficiaries
- Advanced analytics and reporting dashboard
- Multi-language support
- Integration with additional payment methods
- Carbon footprint tracking and rewards

---

**Note**: This system is designed for demonstration and development purposes. For production deployment, additional security audits, compliance reviews, and regulatory approvals may be required.