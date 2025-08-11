use 5.28.0;
use utf8;
use strict;
use warnings;
use feature 'signatures';  no warnings 'experimental::signatures';

use Test2::Bundle::More;

use Data::BI::DAX::Grammar;
use YAML;


# Test cases - now all functions are treated uniformly
my @test_expressions = (
    # Basic expressions
    'Sales[Amount]',
    'Products[Name]',
    '[Amount]',  # Column in current table context
    '42',
    '"Hello World"',
    'TRUE',
    'BLANK()',
    
    # Function calls - all syntactically identical
    'SUM(Sales[Amount])',
    'COUNT(Products[ProductID])',
    'CALCULATE(SUM(Sales[Amount]), Products[Category] = "Electronics")',
    'USERELATIONSHIP(Sales[ProductKey], Products[ProductKey])',
    'CROSSFILTER(Sales[ProductKey], Products[ProductKey], BOTH)',
    'ALL(Sales)',
    'ALL(Sales, Sales[ProductKey])',
    'VALUES(Products[Category])',
    
    # Iterator functions
    'SUMX(Sales, Sales[Amount] * Sales[Quantity])',
    'FILTER(Products, Products[Price] > 100)',
    'ADDCOLUMNS(Sales, "Tax", Sales[Amount] * 0.2)',
    'SUMMARIZE(Sales, Sales[ProductKey], "Total", SUM(Sales[Amount]))',
    
    # Table functions
    'CROSSJOIN(Products, Categories)',
    'UNION(Table1, Table2)',
    'DISTINCT(Products[Category])',
    'TOPN(10, Products, Products[Price])',
    
    # Complex nested expressions
    'CALCULATE(SUM(Sales[Amount]), USERELATIONSHIP(Sales[ProductKey], Products[ProductKey]))',
    'SUMX(FILTER(Sales, Sales[Amount] > 1000), Sales[Amount] * 0.1)',
    'CALCULATE(SUMX(Sales, Sales[Amount] * Sales[Quantity]), Products[Category] = "Books")',
    
    # VAR/RETURN - special syntax
    'VAR Discount = 0.1 RETURN Sales[Amount] * (1 - Discount)',
    'VAR Price = Products[Price] VAR Tax = Price * 0.2 RETURN Price + Tax',
    
    # Logical and arithmetic operations
    'Products[Price] > 100 AND Products[Category] = "Electronics"',
    'Sales[Amount] > 1000 OR Sales[Quantity] > 10',
    'NOT (Products[Discontinued] = TRUE)',
    'Sales[Amount] + Sales[Tax] - Sales[Discount]',
    'Sales[Amount] * (1 + Sales[TaxRate])',
    
    # Date functions (syntactically just function calls)
    'DATE(2023, 12, 25)',
    'YEAR(Sales[OrderDate])',
    'DATEDIFF(Sales[OrderDate], Sales[ShipDate], DAY)',
    
    # Complex real-world examples
    'CALCULATE(DISTINCTCOUNT(Sales[CustomerID]), Sales[Amount] > AVERAGE(Sales[Amount]))',
    'SUMX(TOPN(10, Products, Products[Price]), Products[Price] * Products[UnitsInStock])',
    'DIVIDE(SUM(Sales[Amount]), COUNT(Sales[OrderID]), 0)',

    'CALCULATE(SUMX(FILTER(Sales, Sales[Amount] > 1000), Sales[Amount] * 0.1), Products[Category] = "Electronics")',

    'FOOBAR(1, 2)'

);



for my $expr (@test_expressions) {
  my $result = $expr =~ /$Data::BI::DAX::Grammar::DAX_expression_grammar/ ? \%/ : undef;
  ok $result, $expr;
  note Dump $result;
}


done_testing;


__END__

