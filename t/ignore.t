#!/usr/bin/perl
#
# This file is part of GNU Stow.
#
# GNU Stow is free software: you can redistribute it and/or modify it
# under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# GNU Stow is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
# General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see https://www.gnu.org/licenses/.

#
# Testing ignore lists.
#

use strict;
use warnings;

use File::Temp qw(tempdir);
use Test::More tests => 339;

use testutil;
use Stow::Util qw(join_paths);

init_test_dirs();
cd("$TEST_DIR/target");

my $stow = new_Stow();

sub test_ignores {
    my ($stow_path, $package, $context, @tests) = @_;
    $context ||= '';
    while (@tests) {
        my $path          = shift @tests;
        my $should_ignore = shift @tests;
        my $not = $should_ignore ? '' : ' not';
        my $was_ignored = $stow->ignore($stow_path, $package, $path);
        is(
            $was_ignored, $should_ignore,
            "Should$not ignore $path $context"
        );
    }
}

sub test_local_ignore_list_always_ignored_at_top_level {
    my ($stow_path, $package, $context) = @_;
    test_ignores(
        $stow_path, $package, $context,
        $Stow::LOCAL_IGNORE_FILE             => 1,
        "subdir/" . $Stow::LOCAL_IGNORE_FILE => 0,
    );
}

sub test_built_in_list {
    my ($stow_path, $package, $context, $expect_ignores) = @_;

    for my $ignored ('CVS', '.cvsignore', '#autosave#') {
        for my $path ($ignored, "foo/bar/$ignored") {
            my $suffix = "$path.suffix";
            (my $prefix = $path) =~ s!([^/]+)$!prefix.$1!;

            test_ignores(
                $stow_path, $package, $context,
                $path   => $expect_ignores,
                $prefix => 0,
                $suffix => 0,
            );
        }
    }

    # The pattern catching lock files allows suffixes but not prefixes
    for my $ignored ('.#lock-file') {
        for my $path ($ignored, "foo/bar/$ignored") {
            my $suffix = "$path.suffix";
            (my $prefix = $path) =~ s!([^/]+)$!prefix.$1!;

            test_ignores(
                $stow_path, $package, $context,
                $path   => $expect_ignores,
                $prefix => 0,
                $suffix => $expect_ignores,
            );
        }
    }
}

sub test_user_global_list {
    my ($stow_path, $package, $context, $expect_ignores) = @_;

    for my $path ('', 'foo/bar/') {
        test_ignores(
            $stow_path, $package, $context,
            $path . 'exact'       => $expect_ignores,
            $path . '0exact'      => 0,
            $path . 'exact1'      => 0,
            $path . '0exact1'     => 0,

            $path . 'substring'   => 0,
            $path . '0substring'  => 0,
            $path . 'substring1'  => 0,
            $path . '0substring1' => $expect_ignores,
        );
    }
}

sub setup_user_global_list {
    # Now test with global ignore list in home directory
    $ENV{HOME} = tempdir();
    setup_global_ignore(<<EOF);
exact
.+substring.+ # here's a comment
.+\.extension
myprefix.+       #hi mum
EOF
}

sub setup_package_local_list {
    my ($stow_path, $package, $list) = @_;
    my $package_path = join_paths($stow_path, $package);
    make_path($package_path);
    my $package_ignore = setup_package_ignore($package_path, $list);
    $stow->invalidate_memoized_regexp($package_ignore);
    return $package_ignore;
}

sub main {
    my $stow_path = '../stow';
    my $package;
    my $context;

    # Test built-in list first.  init_test_dirs() already set
    # $ENV{HOME} to ensure that we're not using the user's global
    # ignore list.
    $package = 'non-existent-package';
    $context = "when using built-in list";
    test_local_ignore_list_always_ignored_at_top_level($stow_path, $package, $context);
    test_built_in_list($stow_path, $package, $context, 1);

    # Test ~/.stow-global-ignore
    setup_user_global_list();
    $context = "when using ~/$Stow::GLOBAL_IGNORE_FILE";
    test_local_ignore_list_always_ignored_at_top_level($stow_path, $package, $context);
    test_built_in_list($stow_path, $package, $context, 0);
    test_user_global_list($stow_path, $package, $context, 1);

    # Test empty package-local .stow-local-ignore
    $package = 'ignorepkg';
    my $local_ignore = setup_package_local_list($stow_path, $package, "");
    $context = "when using empty $local_ignore";
    test_local_ignore_list_always_ignored_at_top_level($stow_path, $package, $context);
    test_built_in_list($stow_path, $package, $context, 0);
    test_user_global_list($stow_path, $package, $context, 0);
    test_ignores(
        $stow_path, $package, $context,
        'random'          => 0,
        'foo2/bar'        => 0,
        'foo2/bars'       => 0,
        'foo2/bar/random' => 0,
        'foo2/bazqux'     => 0,
        'xfoo2/bazqux'    => 0,
    );

    # Test package-local .stow-local-ignore with only path segment regexps
    $local_ignore = setup_package_local_list($stow_path, $package, <<EOF);
random
EOF
    $context = "when using $local_ignore with only path segment regexps";
    test_local_ignore_list_always_ignored_at_top_level($stow_path, $package, $context);
    test_built_in_list($stow_path, $package, $context, 0);
    test_user_global_list($stow_path, $package, $context, 0);
    test_ignores(
        $stow_path, $package, $context,
        'random'          => 1,
        'foo2/bar'        => 0,
        'foo2/bars'       => 0,
        'foo2/bar/random' => 1,
        'foo2/bazqux'     => 0,
        'xfoo2/bazqux'    => 0,
    );

    # Test package-local .stow-local-ignore with only full path regexps
    $local_ignore = setup_package_local_list($stow_path, $package, <<EOF);
foo2/bar
EOF
    $context = "when using $local_ignore with only full path regexps";
    test_local_ignore_list_always_ignored_at_top_level($stow_path, $package, $context);
    test_built_in_list($stow_path, $package, $context, 0);
    test_user_global_list($stow_path, $package, $context, 0);
    test_ignores(
        $stow_path, $package, $context,
        'random'          => 0,
        'foo2/bar'        => 1,
        'foo2/bars'       => 0,
        'foo2/bar/random' => 1,
        'foo2/bazqux'     => 0,
        'xfoo2/bazqux'    => 0,
    );

    # Test package-local .stow-local-ignore with a mixture of regexps
    $local_ignore = setup_package_local_list($stow_path, $package, <<EOF);
foo2/bar
random
foo2/baz.+
EOF
    $context = "when using $local_ignore with mixture of regexps";
    test_local_ignore_list_always_ignored_at_top_level($stow_path, $package, $context);
    test_built_in_list($stow_path, $package, $context, 0);
    test_user_global_list($stow_path, $package, $context, 0);
    test_ignores(
        $stow_path, $package, $context,
        'random'          => 1,
        'foo2/bar'        => 1,
        'foo2/bars'       => 0,
        'foo2/bar/random' => 1,
        'foo2/bazqux'     => 1,
        'xfoo2/bazqux'    => 0,
    );

    test_examples_in_manual($stow_path);
    test_invalid_regexp($stow_path, "Invalid segment regexp in list", <<EOF);
this one's ok
this one isn't|*!
but this one is
EOF
    test_invalid_regexp($stow_path, "Invalid full path regexp in list", <<EOF);
this one's ok
this/one isn't|*!
but this one is
EOF
    test_ignore_via_stow($stow_path);
    test_ignore_prevents_folding($stow_path);
}

sub test_examples_in_manual {
    my ($stow_path) = @_;
    my $package = 'ignorepkg';
    my $context = "(example from manual)";

    for my $re ('bazqux', 'baz.*', '.*qux', 'bar/.*x', '^/foo/.*qux') {
        my $local_ignore = setup_package_local_list($stow_path, $package, "$re\n");
        test_ignores(
            $stow_path, $package, $context,
            "foo/bar/bazqux" => 1,
        );
    }

    for my $re ('bar', 'baz', 'qux', 'o/bar/b') {
        my $local_ignore = setup_package_local_list($stow_path, $package, "$re\n");
        test_ignores(
            $stow_path, $package, $context,
            "foo/bar/bazqux" => 0,
        );
    }
}

sub test_invalid_regexp {
    my ($stow_path, $context, $list) = @_;
    my $package = 'ignorepkg';

    my $local_ignore = setup_package_local_list($stow_path, $package, $list);
    eval {
        test_ignores(
            $stow_path, $package, $context,
            "foo/bar/bazqux" => 1,
        );
    };
    like($@, qr/^Failed to compile regexp: Quantifier follows nothing in regex;/,
         $context);
}

sub test_ignore_via_stow {
    my ($stow_path) = @_;

    my $package = 'pkg1';
    make_path("$stow_path/$package/foo/bar");
    make_file("$stow_path/$package/foo/bar/baz");

    setup_package_local_list($stow_path, $package, 'foo');
    $stow->plan_stow($package);
    is($stow->get_tasks(),     0, 'top dir ignored');
    is($stow->get_conflicts(), 0, 'top dir ignored, no conflicts');

    make_path("foo");
    for my $ignore ('bar', 'foo/bar', '/foo/bar', '^/foo/bar', '^/fo.+ar') {
        setup_package_local_list($stow_path, $package, $ignore);
        $stow->plan_stow($package);
        is($stow->get_tasks(), 0, "bar ignored via $ignore");
        is($stow->get_conflicts(), 0, 'bar ignored, no conflicts');
    }

    make_file("$stow_path/$package/foo/qux");
    $stow->plan_stow($package);
    $stow->process_tasks();
    is($stow->get_conflicts(), 0, 'no conflicts stowing qux');
    ok(! -e "foo/bar", "bar ignore prevented stow");
    ok(-l "foo/qux",   "qux not ignored and stowed");
    is(readlink("foo/qux"), "../$stow_path/$package/foo/qux", "qux stowed correctly");
}

sub test_ignore_prevents_folding {
    my ($stow_path) = @_;
    my $s = new_Stow(ignore => ['\\.ignore$']);

    # An ignored descendant must not be exposed by folding its parent.
    make_path("$stow_path/foldpkg/fold-dir/sub");
    make_file("$stow_path/foldpkg/fold-dir/sub/keep");
    make_file("$stow_path/foldpkg/fold-dir/sub/skip.ignore");
    make_file("$stow_path/foldpkg/fold-dir/top");
    $s->plan_stow('foldpkg');
    $s->process_tasks();
    is_dir_not_symlink('fold-dir');
    is_dir_not_symlink('fold-dir/sub');
    is_link('fold-dir/sub/keep',
            "../../$stow_path/foldpkg/fold-dir/sub/keep");
    is_nonexistent_path('fold-dir/sub/skip.ignore');
    is_link('fold-dir/top', "../$stow_path/foldpkg/fold-dir/top");
    is($s->get_conflict_count(), 0, 'no conflicts unfolding for ignore');

    # Control: without ignored descendants, folding still happens.
    make_path("$stow_path/plainpkg/plain-dir");
    make_file("$stow_path/plainpkg/plain-dir/keep");
    $s = new_Stow(ignore => ['\\.ignore$']);
    $s->plan_stow('plainpkg');
    $s->process_tasks();
    is_link('plain-dir', "$stow_path/plainpkg/plain-dir");
    is($s->get_conflict_count(), 0, 'no conflicts folding plain dir');

    # Restowing over an existing folded link must unfold it when an
    # ignored descendant would otherwise be exposed.
    make_path("$stow_path/restowpkg/restow-dir");
    make_file("$stow_path/restowpkg/restow-dir/keep");
    make_file("$stow_path/restowpkg/restow-dir/skip.ignore");
    make_link('restow-dir', "$stow_path/restowpkg/restow-dir");
    $s = new_Stow(ignore => ['\\.ignore$']);
    $s->plan_stow('restowpkg');
    $s->process_tasks();
    is_dir_not_symlink('restow-dir');
    is_link('restow-dir/keep', "../$stow_path/restowpkg/restow-dir/keep");
    is_nonexistent_path('restow-dir/skip.ignore');
    is($s->get_conflict_count(), 0, 'no conflicts restowing folded dir');

    # Refolding during unstow must not re-expose an ignored descendant.
    make_path("$stow_path/refoldpkg/refold-dir");
    make_file("$stow_path/refoldpkg/refold-dir/keep");
    make_file("$stow_path/refoldpkg/refold-dir/skip.ignore");
    make_path('refold-dir');
    make_link('refold-dir/keep',
              "../$stow_path/refoldpkg/refold-dir/keep");
    is($s->foldable('refold-dir'), '',
       'not foldable when package dir has ignored descendant');

    make_path("$stow_path/okpkg/ok-dir");
    make_file("$stow_path/okpkg/ok-dir/keep");
    make_path('ok-dir');
    make_link('ok-dir/keep', "../$stow_path/okpkg/ok-dir/keep");
    ok($s->foldable('ok-dir') ne '',
       'foldable when no ignored descendant');

    # A protected folded directory must keep its link on restow, even
    # when it contains an ignored descendant: unfolding it would leave
    # an empty directory, as stow_contents() skips protected targets.
    make_path("$stow_path/protectedpkg/protected-dir");
    make_file("$stow_path/protectedpkg/protected-dir/keep");
    make_file("$stow_path/protectedpkg/protected-dir/skip.ignore");
    make_file("$stow_path/protectedpkg/protected-dir/.nonstow");
    make_link('protected-dir', "$stow_path/protectedpkg/protected-dir");
    $s = new_Stow(ignore => ['\\.ignore$']);
    $s->plan_stow('protectedpkg');
    $s->process_tasks();
    is_link('protected-dir', "$stow_path/protectedpkg/protected-dir");
    ok(-f 'protected-dir/keep', 'protected dir contents still visible');
    is($s->get_conflict_count(), 0, 'no conflicts restowing protected dir');

    # Overriding a folded link must not refold a directory containing
    # an ignored descendant.
    make_path("$stow_path/overridepkga/override-dir");
    make_file("$stow_path/overridepkga/override-dir/keep-a");
    make_path("$stow_path/overridepkgb/override-dir");
    make_file("$stow_path/overridepkgb/override-dir/keep-b");
    make_file("$stow_path/overridepkgb/override-dir/skip.ignore");
    make_link('override-dir', "$stow_path/overridepkga/override-dir");
    $s = new_Stow(ignore => ['\\.ignore$'], override => ['^override-dir$']);
    $s->plan_stow('overridepkgb');
    $s->process_tasks();
    is_dir_not_symlink('override-dir');
    is_link('override-dir/keep-b',
            "../$stow_path/overridepkgb/override-dir/keep-b");
    is_nonexistent_path('override-dir/skip.ignore');
    is($s->get_conflict_count(), 0, 'no conflicts overriding folded dir');

    # Replacing an invalid link must not fold a directory containing
    # an ignored descendant either.
    make_path("$stow_path/invalidpkg/invalid-dir");
    make_file("$stow_path/invalidpkg/invalid-dir/keep");
    make_file("$stow_path/invalidpkg/invalid-dir/skip.ignore");
    make_invalid_link('invalid-dir', "$stow_path/gonepkg/invalid-dir");
    $s = new_Stow(ignore => ['\\.ignore$']);
    $s->plan_stow('invalidpkg');
    $s->process_tasks();
    is_dir_not_symlink('invalid-dir');
    is_link('invalid-dir/keep', "../$stow_path/invalidpkg/invalid-dir/keep");
    is_nonexistent_path('invalid-dir/skip.ignore');
    is($s->get_conflict_count(), 0, 'no conflicts replacing invalid link');

    # Splitting a folded tree from another stow directory must keep
    # recursing into that directory, not the current one, when an
    # ignored descendant prevents folding a subdirectory.
    make_path('../foreign/foreignpkga/common/sub');
    make_file('../foreign/foreignpkga/common/sub/keep-a');
    make_file('../foreign/foreignpkga/common/sub/skip.ignore');
    make_file('../foreign/.stow');
    make_path("$stow_path/foreignpkgb/common");
    make_file("$stow_path/foreignpkgb/common/other");
    make_link('common', '../foreign/foreignpkga/common');
    $s = new_Stow(ignore => ['\\.ignore$']);
    $s->plan_stow('foreignpkgb');
    $s->process_tasks();
    is_dir_not_symlink('common');
    is_dir_not_symlink('common/sub');
    is_link('common/sub/keep-a',
            '../../../foreign/foreignpkga/common/sub/keep-a');
    is_nonexistent_path('common/sub/skip.ignore');
    is_link('common/other', "../$stow_path/foreignpkgb/common/other");
    is($s->get_conflict_count(), 0,
       'no conflicts splitting foreign folded dir');
}

main();
