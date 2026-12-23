use DynaLoader;
my $library = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
my $symbol = DynaLoader::dl_find_symbol($library, "now_playing_run") or die DynaLoader::dl_error();
DynaLoader::dl_install_xsub("main::now_playing_run", $symbol);
now_playing_run();
