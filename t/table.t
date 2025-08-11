use 5.28.0;
use utf8;
use strict;
use warnings;
use feature 'signatures';  no warnings 'experimental::signatures';

use lib "../../Hash-Type/lib";
use Test2::Bundle::More;
use List::Util qw(sum);
use aliased 'Data::BI::Table';
use Data::BI::Measure -all => {-prefix => "𝕄"};  # U+1D544 MATHEMATICAL DOUBLE-STRUCK CAPITAL M, &Mopf;

binmode STDOUT, ":utf8";


# helper testing functions
sub is_layout         :prototype($$$) ($table, $wanted, $test_name="") {is $table->to_text               . "\n", $wanted, $test_name}
sub is_compact_layout :prototype($$$) ($table, $wanted, $test_name="") {is $table->to_text(compact => 1) . "\n", $wanted, $test_name}

my $t1 = Table->new([qw/foo bar buz/],
                    [[1, 2, 3],
                     [4, 5, 6],
                     [7, 8, 9]]);


subtest 'cell operations' => sub {
  is $t1->[1]{bar}, 5,                                              'row then col';
  is $t1->{bar}[1], 5,                                              'col then row';

  is $t1->[-1]{bar}, 8,                                             'row then col, negative offset';
  is $t1->{bar}[-1], 8,                                             'col then row, negative offset';


  $t1->[1]{bar} = 55;
  is $t1->{bar}[1], 55,                                             'row assign, col read';

  $t1->{bar}[1] = 66;
  is $t1->[1]{bar}, 66,                                             'col assign, row read';

  $t1->{bar}[1] -= 60;
  is $t1->[1]{bar}, 6,                                              'col decrement';

  $t1->[1]{bar} -= 1;
  is $t1->{bar}[1], 5,                                              'row decrement';


  is $t1->rows_count, 3,                                            'rows_count before autovivification';
  $t1->{bar}[4] = 999;
  is $t1->[4]{bar}, 999,                                            'row autovivification';
  is $t1->rows_count, 5,                                            'rows_count after autovivification';
  splice @$t1, 3;
  is $t1->rows_count, 3,                                            'rows_count after splice';
};


subtest 'column operations' => sub {
  is_deeply $t1->{buz},            [3, 6, 9],                       'read single column';
  is_deeply [$t1->@{qw/buz foo/}], [[3, 6, 9],                      
                                    [1, 4, 7]],                     'read slice of columns';
  is_deeply [$t1->%{qw/buz foo/}], [buz => [3, 6, 9],               
                                    foo => [1, 4, 7]],              'read key/value slice of columns';
  $t1->{bar} = [10, 11, 12];                                        
  is_layout $t1, <<~"",                                             'assign whole column';
  ┌─────┬─────┬─────┐
  │ foo │ bar │ buz │
  ├─────┼─────┼─────┤
  │ 1   │ 10  │ 3   │
  │ 4   │ 11  │ 6   │
  │ 7   │ 12  │ 9   │
  └─────┴─────┴─────┘
  
  $t1->{bar} = [undef, 13, 14, undef, 15];                                        
  is_layout $t1, <<~"",                                             'assign whole column with autovivification';
  ┌─────┬─────┬─────┐
  │ foo │ bar │ buz │
  ├─────┼─────┼─────┤
  │ 1   │     │ 3   │
  │ 4   │ 13  │ 6   │
  │ 7   │ 14  │ 9   │
  │     │     │     │
  │     │ 15  │     │
  └─────┴─────┴─────┘
  
  # back to previous state, because $t1 is reused in further tests
  $t1->{bar} = [2, 5, 8];
  splice @$t1, 3;


  my $tr = $t1->transpose;
  is_layout $tr, <<~"",                                             'transpose';
  ┌─────┬───┬───┬───┐
  │ foo │ 1 │ 4 │ 7 │
  ├─────┼───┼───┼───┤
  │ bar │ 2 │ 5 │ 8 │
  │ buz │ 3 │ 6 │ 9 │
  └─────┴───┴───┴───┘
  

  my $from_cols = Table->from(columns => [foo => [1, 3], bar => [2, 4, 6, 8]]);
  is_layout $from_cols, <<~"",                                      'from_columns';
  ┌─────┬─────┐
  │ foo │ bar │
  ├─────┼─────┤
  │ 1   │ 2   │
  │ 3   │ 4   │
  │     │ 6   │
  │     │ 8   │
  └─────┴─────┘
  
};


subtest 'row operations' => sub {
  is_deeply $t1->[1],              {foo=>4, bar=>5, buz=>6},        'read single row';
  is_deeply [$t1->@[0,2]],         [{foo=>1, bar=>2, buz=>3},       
                                    {foo=>7, bar=>8, buz=>9}],      'read slice of rows';
  is_deeply [$t1->%[0,2]],         [0 => {foo=>1, bar=>2, buz=>3},
                                    2 => {foo=>7, bar=>8, buz=>9}], 'read key_value slice of rows';
  is_deeply [$t1->rowvalues], [[1, 2, 3], [4, 5, 6], [7, 8, 9]],    'rowvalues';
};
  

subtest 'bool' => sub {
  ok $t1,                                                           'nonempty table';
  ok !Table->new,                                                   'empty table';
};

subtest 'projections' => sub {
  my $hproj = $t1->hproj(0, 2); 
  ok $hproj->isa('Data::BI::Table'),                                'hproj returns a Table';
  is_deeply $hproj->[0], {foo=>1, bar=>2, buz=>3},                  'hproj line 0';
  is_deeply $hproj->[1], {foo=>7, bar=>8, buz=>9},                  'hproj line 1';
                                                                      
  my $vproj = $t1->vproj(qw/buz foo/);                              
  ok $vproj->isa('Data::BI::Table'),                                'vproj returns a Table';
  is_deeply $vproj->{buz}, [3, 6, 9],                               'vproj col buz';
  is_deeply $vproj->{foo}, [1, 4, 7],                               'vproj col foo';

  my $with_odd_foo = $t1->where(sub {$_->{foo} % 2});
  is_deeply $with_odd_foo->{foo}, [1, 7],                           'where -- using $_';
  $with_odd_foo = $t1->where(sub {shift->{foo} % 2});               
  is_deeply $with_odd_foo->{foo}, [1, 7],                           'where -- using @_';
};


subtest 'sort' => sub {
  my $foo_descending = $t1->sort(sub {$Data::BI::Table::b->{foo} <=> $Data::BI::Table::a->{foo}});
  is_deeply $foo_descending->{foo}, [7, 4, 1],                      'sort foo descending v1';
  $foo_descending = Table->new($t1->columns, [sort {$b->{foo} <=> $a->{foo}} $t1->rows]);
  is_deeply $foo_descending->{foo}, [7, 4, 1],                      'sort foo descending v2';
  $foo_descending = $t1->sort('foo: -num');
  is_deeply $foo_descending->{foo}, [7, 4, 1],                      'sort foo descending v3';
};

subtest 'list-like operations' => sub {
  is_deeply [$t1->map(sub {sum values %$_})], [6, 15, 24],          'map';

  $t1->push([10, 11, 12], [13, 14, 15]);
  is_deeply [$t1->map(sub {sum values %$_})], [6, 15, 24, 33, 42],  'push';
  is_deeply $t1->pop, {foo => 13, bar => 14, buz => 15},            'pop';


  $t1->unshift([-1, -2, -3], [-4, -5, -6]);
  my ($sum1, $sum2) = $t1->map(sub {sum values %$_});
  is_deeply [$sum1, $sum2], [-6, -15],                              'unshift';
  is_deeply $t1->shift, {foo => -1, bar => -2, buz => -3},          'shift';

  my @col_foo_before = $t1->{foo}->@*;
  $t1->reverse;
  my @col_foo_after = $t1->{foo}->@*;
  is_deeply \@col_foo_after, [reverse @col_foo_before],             'reverse';
  $t1->reverse; # back to original order


  my @spliced = $t1->splice(1, 2);
  is_deeply \@spliced, [{foo => 1, bar => 2, buz => 3},
                        {foo => 4, bar => 5, buz => 6}],            'splice with 2 args';
  $t1->splice(1, 0, [99, 88, 77], {foo => 66, bar => 55, buz => 44});
  is_deeply [$t1->@[0..3]], [{foo => -4, bar => -5, buz => -6},
                             {foo => 99, bar => 88, buz => 77},
                             {foo => 66, bar => 55, buz => 44},
                             {foo =>  7, bar =>  8, buz =>  9}],     'splice with 3 args';

  my @expected_foo = map {$_ + 1} $t1->{foo}->@*;
  my @expected_bar = map {$_ - 1} $t1->{bar}->@*;
  $t1->foreach(sub {$_->{foo} += 1})
     ->foreach(sub {shift->{bar} -= 1});
  is_deeply $t1->{foo}, \@expected_foo,                              'foreach col "foo"';
  is_deeply $t1->{bar}, \@expected_bar,                              'foreach col "bar"';
};

subtest 'columns restructuring' => sub {
  $t1->add_col(diff_foo => sub ($row, $table, $ix) {$ix > 0 ? $row->{foo}-$table->[$ix-1]{foo} : 0});
  is_deeply $t1->{diff_foo}, [0, 103, -33, -59, 3],                  'add_col';


  $t1->reorder_cols(qw/diff_foo buz/);
  is_deeply do{($t1->rowvalues)[1]}, [103, 77, 100, 87],             'reorder_cols';

  $t1->delete_cols(qw/bar buz/);
  is_deeply [$t1->@[0..3]], [{foo =>  -3, diff_foo =>   0},
                             {foo => 100, diff_foo => 103},
                             {foo =>  67, diff_foo => -33},
                             {foo =>   8, diff_foo => -59}],         'delete_cols';

  $t1 &= Table->new([qw/foo xyz/], [[1, 2], [3, 4], [5, 6]]);
  is_deeply $t1->{foo}, [-3, 100, 67, 8, 11, 1, 3, 5],               'combine col foo';
  is_deeply $t1->{xyz}, [(undef)x5, 2, 4, 6],                        'combine col xyz';

  my $t2 = $t1 & Table->new([qw/xyz abc/], [[8, 9]]);
  is_deeply $t2->pop, {foo=>undef, diff_foo=>undef, xyz=>8, abc=>9}, 'combined, last row';
  is_deeply $t1->{xyz}, [(undef)x5, 2, 4, 6],                        'combined, original table untouched';
};


subtest 'group_by' => sub {
  my $t3 = Table->new([qw/a  b  c/],
                      [  [1, 2, 3],
                         [1, 2, 4],
                         [1, 2, 5],
                         [1, 3, 1],
                         [4, 5, 6],
                         [4, 5, 7],
                         [4, 5, 2],
                         [7, 8, 9]]);

  my $categorized = $t3->categorize(qw/a b/);
  is_deeply $categorized->{4}{5}, [{a => 4, b => 5, c => 6},
                                   {a => 4, b => 5, c => 7},
                                   {a => 4, b => 5, c => 2}],                       'categorize';

  my $t4 = $t3->group_by([qw/a/], [𝕄sum('c')]);
  is_layout $t4, <<~ "",                                                            'group_by';
  ┌───┬────────┐
  │ a │ sum(c) │
  ├───┼────────┤
  │ 1 │ 13     │
  │ 4 │ 15     │
  │ 7 │ 9      │
  └───┴────────┘
  
  my $t5 = $t3->group_by([qw/a b/], [𝕄min('c'), 𝕄max('c'), 𝕄sum('c')]);
  is_layout $t5, <<~ "",                                                            'pivot 1';
  ┌───┬───┬────────┬────────┬────────┐
  │ a │ b │ min(c) │ max(c) │ sum(c) │
  ├───┼───┼────────┼────────┼────────┤
  │ 1 │ 2 │ 3      │ 5      │ 12     │
  │ 1 │ 3 │ 1      │ 1      │ 1      │
  │ 4 │ 5 │ 2      │ 7      │ 15     │
  │ 7 │ 8 │ 9      │ 9      │ 9      │
  └───┴───┴────────┴────────┴────────┘
  
  $t5 = $t3->group_by([{col_name => 'a', total_name => 'TOT_a'}],
                      [𝕄min('c'), 𝕄max('c'), 𝕄sum('c')],
                      ['b']);
  is_compact_layout $t5, <<~ "",                                                            'pivot 2';
  ┌─────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┐
  │a    │2→min(c)│2→max(c)│2→sum(c)│3→min(c)│3→max(c)│3→sum(c)│5→min(c)│5→max(c)│5→sum(c)│8→min(c)│8→max(c)│8→sum(c)│
  ├─────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┤
  │1    │3       │5       │12      │1       │1       │1       │        │        │        │        │        │        │
  │4    │        │        │        │        │        │        │2       │7       │15      │        │        │        │
  │7    │        │        │        │        │        │        │        │        │        │9       │9       │9       │
  │TOT_a│3       │5       │12      │1       │1       │1       │2       │7       │15      │9       │9       │9       │
  └─────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┘
  
  $t5 = $t3->group_by(['a'],
                      [𝕄min('c'), 𝕄max('c'), 𝕄sum('c')],
                      [{col_name => 'b', total_name => 'TOT_b'}]);
  is_compact_layout $t5, <<~ "",                                                            'pivot 3';
  ┌─┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────┬────────────┬────────────┬────────────┐
  │a│2→min(c)│2→max(c)│2→sum(c)│3→min(c)│3→max(c)│3→sum(c)│5→min(c)│5→max(c)│5→sum(c)│8→min(c)│8→max(c)│8→sum(c)│TOT_b→min(c)│TOT_b→max(c)│TOT_b→sum(c)│
  ├─┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────┼────────────┼────────────┼────────────┤
  │1│3       │5       │12      │1       │1       │1       │        │        │        │        │        │        │1           │5           │13          │
  │4│        │        │        │        │        │        │2       │7       │15      │        │        │        │2           │7           │15          │
  │7│        │        │        │        │        │        │        │        │        │9       │9       │9       │9           │9           │9           │
  └─┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────┴────────────┴────────────┴────────────┘
  
  
  $t5 = $t3->group_by(['a'],
                      [𝕄min('c'), 𝕄max('c'), 𝕄sum('c')],
                      ['_VALUES',
                       {col_name => 'b', total_name => 'TOT_b'}]);
  is_compact_layout $t5, <<~ "",                                                            'pivot 4';
  ┌─┬────────┬────────┬────────┬────────┬────────────┬────────┬────────┬────────┬────────┬────────────┬────────┬────────┬────────┬────────┬────────────┐
  │a│min(c)→2│min(c)→3│min(c)→5│min(c)→8│min(c)→TOT_b│max(c)→2│max(c)→3│max(c)→5│max(c)→8│max(c)→TOT_b│sum(c)→2│sum(c)→3│sum(c)→5│sum(c)→8│sum(c)→TOT_b│
  ├─┼────────┼────────┼────────┼────────┼────────────┼────────┼────────┼────────┼────────┼────────────┼────────┼────────┼────────┼────────┼────────────┤
  │1│1       │1       │        │        │1           │5       │5       │        │        │5           │13      │13      │        │        │13          │
  │4│        │        │2       │        │2           │        │        │7       │        │7           │        │        │15      │        │15          │
  │7│        │        │        │9       │9           │        │        │        │9       │9           │        │        │        │9       │9           │
  └─┴────────┴────────┴────────┴────────┴────────────┴────────┴────────┴────────┴────────┴────────────┴────────┴────────┴────────┴────────┴────────────┘
  
  my $t6 = $t3->group_by(['a'],
                         [𝕄listagg('c', "-")]);
  is_layout $t6, <<~ "",                                                                      'listagg';
  ┌───┬────────────┐
  │ a │ listagg(c) │
  ├───┼────────────┤
  │ 1 │ 3-4-5-1    │
  │ 4 │ 6-7-2      │
  │ 7 │ 9          │
  └───┴────────────┘
  
}; 


subtest 'join' => sub {
  my $instruments = Table->new([ qw/instrument family/],
                               [[qw/piano      keyboards/],
                                [qw/organ      keyboards/],
                                [qw/cembalo    keyboards/],
                                [qw/violin     strings/],
                                [qw/alto       strings/],
                                [qw/cello      strings/],
                                [qw/guitar     plucked/],
                                [qw/lute       plucked/]]);
  my $composers   = Table->new([ qw/name       instrument/],
                               [[qw/bach       organ  /],
                                [qw/bach       cembalo/],
                                [qw/bach       violin /],
                                [qw/beethoven  piano  /],
                                [qw/paganini   violin /],
                                [qw/paganini   guitar /],
                                [qw/josquin           /],
]);

  is_layout $composers->left_join(instrument => $instruments), <<~ "",            'left join';
  ┌───────────┬────────────┬───────────┐
  │ name      │ instrument │ family    │
  ├───────────┼────────────┼───────────┤
  │ bach      │ organ      │ keyboards │
  │ bach      │ cembalo    │ keyboards │
  │ bach      │ violin     │ strings   │
  │ beethoven │ piano      │ keyboards │
  │ paganini  │ violin     │ strings   │
  │ paganini  │ guitar     │ plucked   │
  │ josquin   │            │           │
  └───────────┴────────────┴───────────┘
  
  is_layout $composers->inner_join(instrument => $instruments), <<~ "",            'inner join';
  ┌───────────┬────────────┬───────────┐
  │ name      │ instrument │ family    │
  ├───────────┼────────────┼───────────┤
  │ bach      │ organ      │ keyboards │
  │ bach      │ cembalo    │ keyboards │
  │ bach      │ violin     │ strings   │
  │ beethoven │ piano      │ keyboards │
  │ paganini  │ violin     │ strings   │
  │ paganini  │ guitar     │ plucked   │
  └───────────┴────────────┴───────────┘
  

  is_layout $composers->group_by(['name'], [(𝕄label plays => 𝕄listagg('instrument', ', ', ' and also ')),
                                            𝕄count('instrument')]), <<~ "",  'Measure label';
  ┌───────────┬────────────────────────────────┬──────────────┐
  │ name      │ plays                          │ #instruments │
  ├───────────┼────────────────────────────────┼──────────────┤
  │ bach      │ organ, cembalo and also violin │ 3            │
  │ beethoven │ piano                          │ 1            │
  │ josquin   │                                │ 0            │
  │ paganini  │ violin and also guitar         │ 2            │
  └───────────┴────────────────────────────────┴──────────────┘
  

  is_layout $composers->group_by(['name'], [𝕄first('instrument'), 𝕄last('instrument')]), <<~ "",  'first / last';
  ┌───────────┬───────────────────┬──────────────────┐
  │ name      │ first(instrument) │ last(instrument) │
  ├───────────┼───────────────────┼──────────────────┤
  │ bach      │ organ             │ violin           │
  │ beethoven │ piano             │ piano            │
  │ josquin   │                   │                  │
  │ paganini  │ violin            │ guitar           │
  └───────────┴───────────────────┴──────────────────┘
  


};





done_testing;


__END__

