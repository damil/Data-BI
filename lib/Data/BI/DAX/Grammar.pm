use utf8;
use strict;
use warnings;
use feature qw(signatures say);
no warnings qw(experimental::signatures);

package Data::BI::DAX::Grammar;

use Data::BI::DAX::Functions;
my %DAX_functions = %Data::BI::DAX::Functions::DAX_functions;



our $DAX_expression_grammar = do {
  use Regexp::Grammars 1.058;
  qr{
    <nocontext:>

    \A <MATCH=Expression> \Z

    <rule: Expression>
        <[operand=OrExpression]>+             % <[op=OR]>                <minimize:>
    
    <rule: OrExpression>
        <[operand=AndExpression]>+            % <[op=AND]>               <minimize:>
    
    <rule: AndExpression>
        <[operand=ComparisonExpression]>+     % <[op=ComparisonOp]>      <minimize:>
    
    <rule: ComparisonExpression>
        <[operand=AdditiveExpression]>+       % <[op=AdditiveOp]>        <minimize:>
    
    <rule: AdditiveExpression>
        <[operand=MultiplicativeExpression]>+ % <[op=MultiplicativeOp]>  <minimize:>
    
    <rule: MultiplicativeExpression>
        <[operand=UnaryExpression]>+          % <[op=UnaryOp]>           <minimize:>
    
    <rule: UnaryExpression>
        (?:
            <op=NOT> <operand=UnaryExpression> |
            <MATCH=PrimaryExpression>
        )
    
    <rule: PrimaryExpression>
        (?:
            <FunctionCall>         |
            <ColumnReference>      |
            <TableReference>       |
            <VariableReference>    |
            <VarExpression>        |
            <Literal>              |
            <ParenthesizedExpr>
        )
    
    # Function calls - all treated uniformly
    <rule: FunctionCall>
        <name=%DAX_functions> \( <[args=Expression]>* % <.comma> \)
    
    # VAR/RETURN has special syntax (not a function call)
    <rule: VarExpression>
        <[VarDeclaration]>+
        \bRETURN \s+ <result=Expression>

    <rule: VarDeclaration>
        \bVAR \s+ <variable=Identifier> = <value=Expression> 

    
    # References
    <rule: ColumnReference>
        (?:
            <table=Identifier> \[ <column=Identifier> \] |
            \[ <column=Identifier> \]  # Column in current table context
        )
    
    <rule: TableReference>
        <table=Identifier> (?![(\[])  # Table name not followed by ( or [
    
    <rule: VariableReference>
        <variable=Identifier> (?![(\[])  # Variable name not followed by ( or [
    
    # Literals
    <rule: Literal>
        (?:
            <NumberLiteral>   |
            <StringLiteral>   |
            <BooleanLiteral>  |
            <DateLiteral>     |
            <BlankLiteral>
        )
    
    <rule: NumberLiteral>
        <MATCH=NumberToken>
    
    <token: NumberToken>     -? (?: \d+ (?: \. \d* )? | \. \d+ ) (?: [eE] [+-]? \d+ )?
    
    <rule: StringLiteral>
        " <content=StringContent> "
    
    <token: StringContent>
        (?:[^"\\]|\\.)*
    
    <rule: BooleanLiteral>
        <MATCH=(?:TRUE|FALSE)>
    
    <rule: DateLiteral>
        DATE \( <year=Year>, <month=Month>, <day=Day> \)
    
    <token: Year>             \d{4}
    <token: Month>            \d{1,2}  
    <token: Day>              \d{1,2}
    
    <rule: BlankLiteral>
        BLANK \(\)
    
    # Parenthesized expressions
    <rule: ParenthesizedExpr>
        \( <MATCH=Expression> \)
    
    # Operators
    <token: OR>               (?i: \|\| | OR )
    <token: AND>              (?i: && | AND )
    <token: NOT>              (?i: ! | NOT )
    <token: ComparisonOp>     (?: = | != | \<= | \>= | \< | \> | \<\> )
    <token: AdditiveOp>       (?: \+ | - )
    <token: MultiplicativeOp> (?: \* | / )
    <token: UnaryOp>          (?: \+ | - )
    
    # Basic tokens
    <token: Identifier>       [A-Za-z_][A-Za-z0-9_]*
    <token: comma>            ,
    <token: ws>               \s*
  }xms;
};

1;

