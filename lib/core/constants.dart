import 'package:flutter/material.dart';

/// App-wide constants.
///
/// Every user has the same three accounts. `name` is the stable key stored in
/// the database; `displayName` is only the starting name and can be changed.
class AccountDef {
  final String name;
  final String displayName;
  const AccountDef(this.name, this.displayName);
}

const kDefaultAccounts = [
  AccountDef('spending', 'Spending'),
  AccountDef('savings', 'Savings'),
  AccountDef('other', 'Other'),
];

/// Suggested categories for the entry form. Free text is also allowed —
/// `transactions.category` is plain text in the DB.
const kCategories = [
  'food',
  'transport',
  'shopping',
  'bills',
  'subscriptions',
  'education',
  'entertainment',
  'health',
  'income',
  'transfer',
  'other',
];

const kRupeeSymbol = '₹';

/// Account icon choices. The DB stores the string
/// key; the UI resolves it here. Keys are append-only — never rename one
/// that may already be stored.
const kAccountIcons = <String, IconData>{
  'wallet': Icons.account_balance_wallet_outlined,
  'work': Icons.work_outline_rounded,
  'savings': Icons.savings_outlined,
  'home': Icons.home_outlined,
  'school': Icons.school_outlined,
  'bag': Icons.shopping_bag_outlined,
  'card': Icons.credit_card_outlined,
  'cash': Icons.payments_outlined,
  'bank': Icons.account_balance_outlined,
  'star': Icons.star_outline_rounded,
  'cart': Icons.shopping_cart_outlined,
};

/// The ones offered in the icon picker; the rest only keep old choices working.
const kAccountIconChoices = ['wallet', 'work', 'savings', 'home', 'school', 'bag'];

/// Fallback icon key per fixed account when `icon` is null in the DB.
const kDefaultAccountIcon = <String, String>{
  'spending': 'wallet',
  'daily': 'wallet',
  'savings': 'savings',
  'other': 'card',
  'business': 'work',
};

IconData accountIconFor(String? iconKey, String accountName) =>
    kAccountIcons[iconKey] ??
    kAccountIcons[kDefaultAccountIcon[accountName]] ??
    Icons.savings_outlined;

/// What an account is for, keyed by the stable `name` and never by the display
/// name, which the user can change freely. Used by the parser and by Ask.
/// 'daily' and 'business' are older keys that may still be in the database.
const kAccountRoles = <String, String>{
  'spending': 'everyday spending',
  'daily': 'everyday spending',
  'savings': 'money kept aside',
  'other': 'anything kept separate',
  'business': 'work costs',
};

/// Display order: the everyday account first. Unknown keys go last.
const kAccountDisplayOrder = [
  'spending',
  'daily',
  'savings',
  'business',
  'other',
];

int accountSortIndex(String name) {
  final i = kAccountDisplayOrder.indexOf(name);
  return i == -1 ? kAccountDisplayOrder.length : i;
}

/// Income of any kind: 'income', or a longer name such as 'rental income'.
bool isIncomeCategory(String category) {
  final key = category.trim().toLowerCase();
  return key == 'income' || key.endsWith(' income');
}
