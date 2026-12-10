% Load a prefix of the Tiny Shakespeare dataset, for
% test-bigram-tiny-shakespeare.metta.
%
%   loadText(+N, -Text)
%
% Text is the first N characters of Tiny Shakespeare.  The dataset is
% downloaded into data/tinyshakespeare.txt (relative to the directory of
% the MeTTa file being loaded) if it is not there yet, as bigram.py does.
%
% Loading the dataset cannot be done in MeTTa because MeTTa has no file
% access, hence this Prolog helper.

:- use_module(library(filesex)).
:- use_module(library(process)).

tinyshakespeare_url('https://raw.githubusercontent.com/karpathy/char-rnn/master/data/tinyshakespeare/input.txt').

loadText(N, Text) :-
    must_be(integer, N),
    dataset_file(File),
    (   exists_file(File)
    ->  true
    ;   download_dataset(File)
    ),
    read_file_to_string(File, All, [encoding(utf8)]),
    string_length(All, Length),
    (   Length >= N
    ->  sub_string(All, 0, N, _, Text)
    ;   format(user_error,
               "loadText: ~w only contains ~w characters, ~w requested~n",
               [File, Length, N]),
        fail
    ).

% The dataset lives next to the MeTTa file, under data/
dataset_file(File) :-
    (   current_predicate(working_dir/1),
        working_dir(Base)
    ->  true
    ;   absolute_file_name('.', Base, [file_type(directory)])
    ),
    directory_file_path(Base, 'data/tinyshakespeare.txt', File).

% Download the dataset, to a temporary file first so that an interrupted
% download does not leave a truncated dataset behind.
download_dataset(File) :-
    tinyshakespeare_url(URL),
    file_directory_name(File, Dir),
    make_directory_path(Dir),
    atomic_list_concat([File, '.tmp'], TmpFile),
    format(user_error, "loadText: downloading ~w~n", [URL]),
    (   download_to(TmpFile, URL)
    ->  rename_file(TmpFile, File),
        format(user_error, "loadText: saved to ~w~n", [File])
    ;   (   exists_file(TmpFile)
        ->  catch(delete_file(TmpFile), _, true)
        ;   true
        ),
        format(user_error,
               "loadText: cannot download the dataset, download~n  ~w~nmanually into ~w~n",
               [URL, File]),
        fail
    ).

download_to(TmpFile, URL) :-
    (   download_with(curl, ['-fsSL', '-o', TmpFile, URL])
    ;   download_with(wget, ['-q', '-O', TmpFile, URL])
    ),
    exists_file(TmpFile),
    size_file(TmpFile, Size),
    Size > 0.

download_with(Program, Args) :-
    catch(process_create(path(Program), Args, [process(PID)]), _, fail),
    process_wait(PID, Status),
    Status == exit(0).
