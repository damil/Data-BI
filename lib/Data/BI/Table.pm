use Data::BI::Base;


#######################################################################
package Data::BI::Table; #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~#
#######################################################################
use Carp               qw/croak/;
use Scalar::Does       qw/does/;
use Scalar::Util       qw/refaddr/;
use List::Categorize;
use List::Util         qw/pairs pairmap pairkeys pairvalues uniq max/;
use Data::Reach        qw/map_paths each_path/;
use Text::Table::Tiny  qw/generate_table/;
use Hash::Type 2.01;
use Module::Load       qw/load/;

use version 0.77; our $VERSION = version->declare("v0.0.1");

our $COL_JOIN_CHAR = "→"; # chosen to be a visible char unlikely to be present in table values

use overload '@{}'  => \&as_arrayref,
             '%{}'  => \&as_hashref,
             '&'    => \&combined,
             '&='   => \&combine, 
             '""'   => \&as_string,
             'bool' => \&as_bool;

#======================================================================
# constructors
#======================================================================

sub new ($class, $columns = [], $rows = []) {

  $columns      = Hash::Type->new(@$columns) unless does($columns, 'Hash::Type');
  my @tied_rows = $columns->instantiate(@$rows);
  my $types;     # TODO : arrayref of types associated to columns -- used for validation and for sorting
  my $indices   = $columns->new; # like 'keys' in the sense of  BI -- index into rows from a column value

  # internal representation as a ref to an arrayref so that overloaded @{} or %{} do not interfere -- see L<overload>
  bless \ [$columns, \@tied_rows, $types, $indices], $class;
}


sub from ($class, $from, @from_args) {
  my $from_class = "Data::BI::Table::From::" . ucfirst($from);
  load $from_class;
  $from_class->new_table(@from_args);
}


#======================================================================
# simple accessors
#======================================================================

sub columns    ($self) {my ($columns, $rows) = @$$self; $columns                           }
sub rows       ($self) {my ($columns, $rows) = @$$self; @$rows                             }
sub rowsref    ($self) {my ($columns, $rows) = @$$self; $rows                              }
sub rowvalues  ($self) {my ($columns, $rows) = @$$self; map {[$columns->values($_)]} @$rows}
sub rows_count ($self) {my ($columns, $rows) = @$$self; scalar @$rows                      }
sub cols_count ($self) {my ($columns, $rows) = @$$self; $columns->count                    }

sub indices    ($self) {my ($columns, $rows, $types, $indices) = @$$self; $indices         }

#======================================================================
# implementations for overloaded operators
#======================================================================

sub as_hashref ($self, $other_operand, $is_swap) { # see L<overload>. Last 2 args are unused here but must be present in the signature
  my $tied_columns  = Data::BI::Table::TiedColumns->new($self);
  my @vertical_cols = map {tie my @vals, 'Data::BI::Table::TiedColumn', $self, $_; \@vals}
                          $self->columns->names;
  my %h;
  tie %h, $tied_columns, @vertical_cols;
  return \%h;
}

sub as_arrayref ($self, $other_operand, $is_swap) {
  my ($columns, $rows) = @$$self;
  $rows;    # MAYBE TODO : TiedRows, implementing a STORE method that would call $columns->instantiate. 
            # This current implementation does not support $table->[$row_index] = \@new_values_for_row.
            # However, $table->splice($row_index, 1, \@new_values_for_row) does work.
}


sub as_string ($self, $other_operand, $is_swap) {
  $self->to_text;
}

sub to_text ($self, @params) {
  generate_table(header => [$self->columns->names],
                 rows   => [$self->rowvalues],
                 style  => 'boxrule',
                 @params);
}

sub combine ($self, $other_table, $is_swap=undef, $=undef, $is_bitwise=undef) {
  my ($columns, $rows) = @$$self;
  $columns->add($other_table->columns->names);
  $self->push($other_table->rows);
  return $self;
}

sub combined ($self, $other_table, $is_swap=undef, $=undef, $is_bitwise=undef) {
  $self->clone->combine($other_table);
}

sub as_bool ($self, $other_operand, $is_swap) {
  my ($columns, $rows) = @$$self;
  scalar @$rows;
}



#======================================================================
# methods that return records from a table
#======================================================================

sub grep ($self, $condition) {
  grep {$condition->($_)} $self->rows; # $condition can access the row either through $_ or through shift 
}

sub map ($self, $transformer) {
  CORE::map {$transformer->($_)} $self->rows; # $transformer can access the row either through $_ or through shift 
}

sub categorize ($self, @col_names) {
  my @subcols_ix = @{$self->columns}{@col_names};
  my %tree = List::Categorize::categorize {my $tied = (tied %$_); $tied->@[@subcols_ix]} $self->rows;
  \%tree;
}


sub head ($self, $size) {List::Util::head($size, $self->rows)}
sub tail ($self, $size) {List::Util::tail($size, $self->rows)}

#======================================================================
# methods to build derived tables
#======================================================================

sub clone ($self) {
  my $class = ref $self;
  $class->new($self->columns->clone, [$self->rowvalues]);
}


sub hproj ($self, @row_indices) { # horizontal projection
  my $class   = ref $self;
  my @subrows = ($self->rows)[@row_indices];
  $class->new($self->columns, \@subrows);
}

sub vproj ($self, @col_names) { # vertical projection
  my $class = ref $self;

  # for speed, compute column indices only once, and then grab values from the internal representation of rows
  my @subcols_ix     = @{$self->columns}{@col_names};
  my $columns_class  = ref $self->columns;
  my $sub_columns    = $columns_class->new(@col_names);
  my @projected_rows = map {$sub_columns->new((tied %$_)->@[@subcols_ix])} $self->rows;

  $class->new($sub_columns, \@projected_rows);
}


sub transpose ($self) {
  my $class = ref $self;

  my @transposed  = map {[$_, $self->{$_}->@*]} $self->columns->names;
  my $new_columns = shift @transposed;
  $class->new($new_columns, \@transposed);
}


sub where ($self, $condition) {
  my $class = ref $self;
  my @filtered_rows = $self->grep($condition);
  $class->new($self->columns, \@filtered_rows);
}


sub sort ($self, $comparer, @rest) {
  my $class = ref $self;
  if (@rest || ! does $comparer, '&{}') {
    $comparer = $self->columns->cmp($comparer, @rest); # comparison function compiled from Hash::Type
  }
  my @sorted_rows = sort $comparer $self->rows;

  $class->new($self->columns, \@sorted_rows);
}


sub group_by ($self, $row_group_params, $measures, $col_group_params = []) {
  my $class = ref $self;

  # put grouping params in canonical form (list of hashrefs with 3 keys)
  my %group_by = pairmap {$a => [map {ref $_ ? $_
                                             : {col_name => $_, sort => undef, total_name => undef}} @$b]}
                         (row => $row_group_params,
                          col => $col_group_params);

  # default position for aggregated values : at the end of $col_groups
  push $group_by{col}->@*, {col_name => '_VALUES', sort => undef, total => undef}
    unless grep {$_->{col_name} eq '_VALUES'} $group_by{row}->@*, $group_by{col}->@*;

  # measures as pairs [$name, $aggregator]. Not using a hash because the order is important
  my @measure_pairs = pairs @$measures;

  # build columns and rows through an auxiliary class
  my $builder = Data::BI::Table::_GroupByBuilder->new(group_by      => \%group_by, 
                                                           measure_pairs => \@measure_pairs,
                                                           table         => $self);
  my $root      = $builder->root;
  my $new_cols  = $builder->columns;
  my $new_rows  = $builder->rows($root, $new_cols);

  # build a new table
  $class->new($new_cols, $new_rows);
}


sub left_join ($self, $foreign_key, $other_table, $other_table_key = undef, $joined_cols = undef) {
  $self->clone->join($foreign_key, $other_table, $other_table_key, $joined_cols);
}


sub inner_join ($self, $foreign_key, $other_table, $other_table_key = undef, $joined_cols = undef) {
  $self->where(sub {$_->{$foreign_key}})->join($foreign_key, $other_table, $other_table_key, $joined_cols);
}





#======================================================================
# mutating methods
#======================================================================

# acting on rows
# -------------
sub push    ($self, @more_rows)   {my ($columns, $rows) = @$$self;
                                   push @$rows, $columns->instantiate(@more_rows); }
sub pop     ($self)               {my ($columns, $rows) = @$$self;
                                   pop @$rows;}
sub unshift ($self, @more_rows)   {my ($columns, $rows) = @$$self;
                                   unshift @$rows, $columns->instantiate(@more_rows);}
sub shift   ($self)               {my ($columns, $rows) = @$$self;
                                   shift @$rows;}
sub splice  ($self, @splice_args) {my ($columns, $rows) = @$$self;
                                   my @new_row_args = splice @splice_args, 2;
                                   CORE::push @splice_args, $columns->instantiate(@new_row_args) if @new_row_args;
                                   (\&CORE::splice)->($rows, @splice_args);} # special syntax for bypassing prototypes
sub foreach ($self, $transformer) {my ($columns, $rows) = @$$self;
                                   my $ix = 0;
                                   $transformer->($_, $self, $ix++) foreach @$rows;
                                   @$rows = $columns->instantiate(@$rows);
                                   return $self;}
sub reverse ($self)               {my ($columns, $rows) = @$$self;
                                   $$self->[1] = [reverse @$rows];
                                   return $self;}


# acting on columns 
# -----------------
sub add_col ($self, $col, $mkval,
             $TODO_type = undef)  {$self->columns->add($col);
                                   my $ix = 0;
                                   $_->{$col} = $mkval->($_, $self, $ix++) foreach $self->rows;
                                   return $self;}
# THINK : pass several cols, with optional types, and an optional row_maker


sub delete_cols ($self, @cols)    {my $mutator = $self->columns->delete(@cols);
                                   $mutator->($_) foreach $self->rows;
                                   $mutator->($self->indices);
                                   return $self;}

sub reorder_cols ($self, @cols)   {my $mutator = $self->columns->reorder(@cols);
                                   $mutator->($_) foreach $self->rows;
                                   $mutator->($self->indices);
                                   return $self;}

# joining another table
# ---------------------
sub join ($self, $foreign_key, $other_table, $other_table_key = undef, $joined_cols = undef) {
  $other_table_key //= $foreign_key;
  if (!$joined_cols) {
    $joined_cols = [$other_table->columns->names];
    $joined_cols = [grep {$_ ne $other_table_key} @$joined_cols] if $other_table_key eq $foreign_key;
  }
  $self->columns->add(@$joined_cols);
  my $remote_index = $other_table->index($other_table_key);
 ROW:
  foreach my $row ($self->rows) {
    my $fk            = $row->{$foreign_key} or next ROW;
    my $joined_record = $remote_index->{$fk} or croak "join(): no record to join for value '$fk' in column '$foreign_key'";
    $row->{$_} = $joined_record->{$_} foreach @$joined_cols;
  }
  return $self;
}



#======================================================================
# operations on indices
#======================================================================

sub index ($self, $col) {
  $self->indices->{$col} //= {map {$_->{$col} => $_} $self->rowsref->@*};
}

sub by_key ($self, $col, $val) {
  $self->index($col)->{$val};
}

sub reset_index ($self, @cols) {
  undef $self->indices->{$_} foreach @cols;
}

sub reset_indices ($self) {
  my $indices = $self->indices;
  my @cols_with_indices = grep {$indices->{$_}} keys %$indices;
  $self->reset_index(@cols_with_indices);
}




=begin NOTES

The current design for indices is really minimal :

  - indices are lazily constructed when needed
  - indices are NOT updated automatically after mutating operations. Clients should call ->reset_indices();
  - indices do not check for unicity of keys. In case of duplicates, the latest row wins.

This may change in the future


THINK
  - support tuples of cols
  - change internal representation (list or simple hashref)
  - optional strict index (does not allow duplicates)


=end NOTES


=cut









#######################################################################
package Data::BI::Table::TiedColumn; #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~#
#######################################################################
use Carp qw/croak/;

sub TIEARRAY     ($class, $table, $col) {bless [$table, $col], $class} # THINK: should weaken $table ?
sub table        ($self)                {$self->[0]}
sub col          ($self)                {$self->[1]}

sub FETCH:lvalue ($self, $ix)           {my $columns = $self->table->columns;
                                         my $rows    = $self->table->rowsref;
                                         push @$rows, $columns->new() while $ix > $#$rows; # autovivify rows if necessary
                                         $rows->[$ix]{$self->col}}
sub FETCHSIZE    ($self)                {scalar $self->table->rowsref->@*}
sub STORESIZE    ($self, $new_size)     {croak "cannot resize a table column -- operate on rows"}
sub STORE        ($self, $ix, $val)     {$self->FETCH($ix) = $val}
sub CLEAR        ($self)                {croak "cannot clear a table column -- operate on rows"}
sub POP          ($self)                {croak "cannot pop from a table column -- operate on rows"}
sub PUSH         ($self, @vals)         {croak "cannot push to a table column -- operate on rows"}
sub SHIFT        ($self)                {croak "cannot shift from a table column -- operate on rows"}
sub UNSHIFT      ($self, @vals)         {croak "cannot unshift to a table column -- operate on rows"}
sub EXISTS       ($self, $ix)           {exists $self->table->rows->[$ix]}
sub DELETE       ($self, $ix)           {croak "cannot delete within a table column -- operate on rows"}

# Note: no implementation for UNTIE, DESTROY, EXTEND


#######################################################################
package Data::BI::Table::TiedColumns; #~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~#
#######################################################################
use parent 'Hash::Type';
use Carp               qw/croak/;
use Scalar::Does       qw/does/;

our $reserved_table_field = "\0HTtable\0"; # special reserved hash entry


sub new ($class, $table) {
  my $self = $class->SUPER::new($table->columns->names);
  $self->{$reserved_table_field} = $table;  # THINK: should weaken  ?
  return $self;
}


sub STORE ($self, $key, $vals) {
  my $col_ix = $self->[0]{$key} or croak "can't STORE, this table has no column '$key'";
  does $vals, '@{}'             or croak "value assigned to column '$key' should be an arrayref";
  
  # in each tied table row, 
  my $table = $self->[0]{$reserved_table_field};
  my $rows  = $table->rowsref;
  foreach my $ix (0 .. $#$vals) {
    my $row = $rows->[$ix] //= $table->columns->new;
    (tied %$row)->[$col_ix] = $vals->[$ix];
  }
}


#######################################################################
package Data::BI::Table::_GroupByBuilder; #~~~~~~~~~~~~~~~~~~~~~~~~~~~#
#######################################################################
use Data::Reach        qw/each_path/;
use List::Categorize;
use List::Util         qw/uniq/;
use Data::BI::Measure;

# just plain old-style OO because this is an internal class. Maybe this will be Mooseified one day.
sub new ($class, %params) {bless \%params, $class}
# %params : group_by (hashref), measure_pairs (arrayref), table (instance of Table)


sub root ($self) {$self->datatree(row => (0, $self->{table}->rowsref))}


sub datatree ($self, $group_kind, $group_level, $rows_in_group, $aggregator = undef) {
  my $group           = $self->{group_by}{$group_kind}[$group_level];
  my $is_last_level   = $group_level == $self->{group_by}{$group_kind}->$#*;
  my $recurse_to_cols = $group_kind eq 'row';

  my %tree;

  # if required, compute the measures for this whole group (like 'display total' in Excel)
  if (my $tot = $group->{total_name}) {
    $tree{$tot} = $recurse_to_cols ? $self->datatree(col => (0, $rows_in_group, $aggregator))
                                   : $aggregator ? $aggregator->(@$rows_in_group)
                                                 : do {local $Data::BI::Measure::cached_stats;
                                                       +{map {my ($measure_name, $measure_code) = @$_;
                                                              ($measure_name => $measure_code->(@$rows_in_group))} $self->{measure_pairs}->@*}};
  }
  

  # special handling if this group is the row or the column where measure results are to be displayed
  # (like the "values" entry in Excel pivot tables)
  if ($group->{col_name} eq '_VALUES') { 
    local $Data::BI::Measure::cached_stats;
    foreach my $pair ($self->{measure_pairs}->@*) {
      my ($measure_name, $measure_code) = @$pair;
      $tree{$measure_name} = $is_last_level ? $measure_code->(@$rows_in_group)
                                            : $self->datatree($group_kind, $group_level+1, $rows_in_group, $measure_code);
    }
  }

  # otherwise, get distinct values (i.e. "categories") for this group level and recurse for each subgroup  
  else {
    my %categorized = List::Categorize::categorize  {$_->{$group->{col_name}}} @$rows_in_group;
    # TODO : sort categ keys
    while (my ($categ, $rows_in_categ) = each %categorized) {
      $tree{$categ} = $is_last_level ? $recurse_to_cols ? $self->datatree(col => (0, $rows_in_categ, $aggregator))
                                                        : $aggregator->(@$rows_in_categ)
                                     : $self->datatree($group_kind => ($group_level+1, $rows_in_categ, $aggregator));
    }
  }


  return \%tree;
}


sub columns ($self) {

  # columns for the resulting table : start with the row dimensions, and possibly the "values" column
  my @new_cols = map {$_->{col_name}} $self->{group_by}{row}->@*;
  push @new_cols, '_VALUES'  if  $self->{measure_pairs}->@* > 1 
                             and grep {$_->{col_name} eq '_VALUES'} $self->{group_by}{row}->@*;

  # number of such columns
  $self->{n_row_cols} = @new_cols;

  # add columns for all combinations of the col dimensions
  my @pivot_dimensions = map {$self->pivot_dimension($_)} $self->{group_by}{col}->@*;
  push @new_cols, map {$self->flatten_tuple(@$_)} $self->cartesian_product(@pivot_dimensions);

  return Hash::Type->new(@new_cols);
}


sub rows ($self, $root, $cols_type) {

  # generate rows by walking the tree, first on the row dimensions, then on the col dimensions
  my @new_rows;
  my $row_iterator = each_path $root, $self->{n_row_cols};
  while (my ($row_vals, $cols_subtree) = $row_iterator->()) {
    my $new_row      = $cols_type->new(@$row_vals); 
    my $col_iterator = each_path $cols_subtree;
    while (my ($col_vals, $value) = $col_iterator->()) {
      my $col_key = $self->flatten_tuple(@$col_vals);
      $new_row->{$col_key} = $value;
    }
    push @new_rows, $new_row;
  }

  return \@new_rows;
}


sub pivot_dimension ($self, $group) {
  my $col_name = $group->{col_name};
  return $col_name eq '_VALUES' ? [map {$_->key} $self->{measure_pairs}->@*]
                                : do {my @vals = uniq $self->{table}{$col_name}->@*;
                                      push @vals, $group->{total_name} if $group->{total_name};
                                      \@vals};
}


sub cartesian_product ($self, @lists) {
  my @product = ([]);
  while (my $list = pop @lists) {
    @product = map {my $item = $_; map {[$item, @$_]} @product} @$list;
  }
  return @product;
}


sub flatten_tuple ($self, @vals) {
  no warnings 'uninitialized';
  join $Data::BI::Table::COL_JOIN_CHAR, @vals;
}




#######################################################################
1;
#######################################################################



__END__


=head1 NAME

Data::BI::Table - data table for the Perl Business Intelligence project

=head1 SYNOPSIS

  use aliased 'Data::BI::Table'; # becomes available under name 'Table' -- see L<aliased>

  my $t = Table->new([qw/foo bar buz/],
                     [[1, 2, 3],
                      [4, 5, 6],
                      [7, 8, 9]]);

  # cell operations
  print $t->[1]{bar};                                            # =5 (key 'bar' of row 1)
  print $t->{bar}[1];                                            # =5 (element 1 of column 'bar')
  $t->[1]{bar} = 55;                                             # can write into a key of a row
  $t->{bar}[1] = 66;                                             # can write into an element of a column
                                                                 
  # column operations                                            
  my $col_foo = $t->{foo};                                       # =[1, 4, 7] (single column)
  my @cols    = $t->%{qw/bar foo/};                              # =([2, 5, 8], [1, 4, 7]) (slice)
  $t->{buz}   = [10, 11, 12];                                    # replaces values in column
  $t->{buz}   = [13, 14, 15, 16, 17];                            # replaces values in column with autovivification of new rows
  $t->add_col(foobar => sub ($row) {$row->{foo} + $row->{bar}}); # adds a new computed column
  $t->reorder_cols(qw/buz bar foo/);                             # changes column order
  $t->delete_cols(qw/bar buz/);                                  # deletes columns


--TO BE REVISED--




  # row operations
  my $row_1   = $t->[1];           # {foo=>4, bar=>5, buz=>6}
  my @2rows   = $t->@[0, 2];       # ({foo=>1, bar=>2, buz=>3}, {foo=>7, bar=>8, buz=>9})
  $t->[0] = {foo=>11, bar=>22, buz=>33} # replaces values in the first row
  $t->[2]{foo = 654;               ## !! needs nested tied objects 

  $t->push(), pop, shift, unshift
  $t->grep, map  => yield perl datastructures
  $t->where      => yield subtable

  Q: soft


  # projections yielding other table objects
  $t->cols(qw/buz foo/);       # col projection
  $t->rows(3, 2);              # row projection
  $t->subtable([qw/buz foo/], [3, 2]);     # both


=head1 DESCRIPTION

This class is part of the L<Data::BI> project, a collection of Perl
classes for data manipulation inspired by Microsoft's Power Query and
Power Pivot technology -- but it can be used as a single, standalone class.





=head1 DESIGN PRINCIPLES

=head2 Concepts map

=over

=item *

A  BI B<list> is implemented as a Perl array, 0-indexed.
List items are accessed through usual Perl syntax, where the index is
in square brackets, i.e. C<< $list->[$ix] >>; this is different
from list item access in Power Query. which uses curly braces (i.e. C<<list{ix}>>).


=item *

A  BI B<record> is implemented as a Perl hash tied to a L<Hash::Type> instance,
keeping an ordered list of hash keys ("names" in Power BI parlance).
Record values are accessed through usual Perl syntax, where the field name
is in curly braces, i.e C<< $record->{$field_name} >>; this is different
from record value access in Power Query, which uses square brackets (i.e C<<record[field_name]>>).


=item *

A  BI B<table> is implemented as an instance of L<Data::BI::Table>.
TODO: expand.

=back




WARN : references & mutations (not like a purely lazy functional language)



=head2 Differences from Power BI

- not functional / lazy


=head2 Differences from Pandas/R

- no index for rows (just numerical position)
- 


=head1 CAVEATS





=head1 SEE ALSO

=over

=item L<Data::Table>

=item L<Data::Frame>

similar purpose, on top of L<PDL>



=item L<Data::CTable>

Old (2002)

=item L<DataCube>

=back




Data::Dataset::Classic

L<https://en.wikipedia.org/wiki/OLAP_cube>










=cut




TODO
  - index : support multicols, implement through categorize()
  - measures : design a DSL
      Measure->min('foo') : sub {min map {

  - item access by record
  - types & sorting -- most probably within Hash::Type
   - adaptors (Excel, plain text, DBIDM)
  - check for circular links -- use weaken ?
  - transpose
  - describe (count / mean / std / min / max / quartiles)
  - selection by label ?? (see pandas)

  pivot = pandas unstack()
  unpivot = pandas.stack



  { any; none; null; logical; number; time; date; datetime; datetimezone; duration; text; binary; type; list; record; table; function; anynonnull }
  A Primitive Type is one from this list of M keywords.


  The set of all M types is the union of these six sets of types:
Function Types, List Types, Record Types, Table Types, Primitive Types, and Nullable Types.


  Types for *tables* (not for records).
  
