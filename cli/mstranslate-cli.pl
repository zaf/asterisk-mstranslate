#!/usr/bin/env perl

#
# Script that uses Azure AI Translator for text translation.
#
# Copyright (C) 2012 - 2014, Lefteris Zafiris <zaf@fastmail.com>
#
# This program is free software, distributed under the terms of
# the GNU General Public License Version 2.
#
# Create an Azure AI Translator resource, then set MSTRANSLATE_SUBSCRIPTION_KEY
# and, for regional resources, MSTRANSLATE_SUBSCRIPTION_REGION in the process
# environment:
# https://learn.microsoft.com/azure/ai-services/translator/
#

use warnings;
use strict;
use Getopt::Std;
use URI::Escape qw(uri_escape);
use LWP::UserAgent;
use Encode qw(encode decode);
use JSON::PP qw(encode_json decode_json);

# --------------------------------------- #
# Read credentials from the environment, not command-line arguments. #
my $subscription_key = $ENV{MSTRANSLATE_SUBSCRIPTION_KEY} || "";
my $subscription_region = $ENV{MSTRANSLATE_SUBSCRIPTION_REGION} || "";
# --------------------------------------- #

my %options;
my $input;
my $in_lang;
my $out_lang;
my $url;
my $ua;
my $timeout = 15;
my $host    = "api.cognitive.microsofttranslator.com";

VERSION_MESSAGE() if (!@ARGV);

getopts('o:l:t:f:hqev', \%options);

# Dislpay help messages #
VERSION_MESSAGE() if (defined $options{h});

if (!$subscription_key) {
	say_msg("Set MSTRANSLATE_SUBSCRIPTION_KEY in the environment.");
	exit 1;
}

lang_list() if (defined $options{v});

# check if language settings are valid #
if (defined $options{l}) {
	if ($options{l} =~ /\A[a-zA-Z]{2,3}(?:-[a-zA-Z0-9]{2,8})*\z/) {
		$in_lang = uri_escape($options{l});
	} else {
		say_msg("Invalid input language setting. Using auto-detect.");
	}
}

if (defined $options{o}) {
	if ($options{o} =~ /\A[a-zA-Z]{2,3}(?:-[a-zA-Z0-9]{2,8})*\z/) {
		$out_lang = uri_escape($options{o});
	} else {
		say_msg("Invalid output language setting. Aborting.");
		exit 1;
	}
} else {
	print "Performing language detection.\n" if (!defined $options{q});
}

# Get input text #
if (defined $options{t}) {
	$input = $options{t};
} elsif (defined $options{f}) {
	if (open(my $fh, "<", "$options{f}")) {
		$input = do { local $/; <$fh> };
		close($fh);
	} else {
		say_msg("Cant read file $options{f}");
		exit 1;
	}
} else {
	say_msg("No text passed for translation.");
	exit 1;
}

$input = decode('utf8', $input);
for ($input) {
	s/[\\|*~<>^\n\(\)\[\]\{\}[:cntrl:]]/ /g;
	s/\s+/ /g;
	s/^\s|\s$//g;
	if (!length) {
		say_msg("No text passed for translation.");
		exit 1;
	}
}

# Initialise User agent #
$url = "https://" . $host;
$ua  = LWP::UserAgent->new(ssl_opts => {verify_hostname => 1});
$ua->env_proxy;
$ua->timeout($timeout);

if ($in_lang && $out_lang) {
	$url .= "/translate?api-version=3.0&from=$in_lang&to=$out_lang";
} elsif (!$in_lang && $out_lang) {
	$url .= "/translate?api-version=3.0&to=$out_lang";
} elsif (!$out_lang) {
	$url .= "/detect?api-version=3.0";
}

my $request = HTTP::Request->new('POST' => "$url");
$request->header('Ocp-Apim-Subscription-Key' => $subscription_key);
$request->header('Ocp-Apim-Subscription-Region' => $subscription_region) if ($subscription_region);
$request->header('Content-Type' => 'application/json; charset=UTF-8');
$request->content(encode_json([{Text => $input}]));
my $response = $ua->request($request);
if (!$response->is_success) {
	say_msg("Failed to fetch translation data.");
	exit 1;
} else {
	my $data = decode_json($response->content);
	if (ref($data) ne 'ARRAY' || ref($data->[0]) ne 'HASH') {
		say_msg("Invalid response from translation service.");
		exit 1;
	}
	if ($out_lang) {
		if (ref($data->[0]{translations}) ne 'ARRAY'
			|| ref($data->[0]{translations}[0]) ne 'HASH'
			|| !defined($data->[0]{translations}[0]{text})
			|| ref($data->[0]{translations}[0]{text})) {
			say_msg("Invalid response from translation service.");
			exit 1;
		}
		print encode('utf8', $data->[0]{translations}[0]{text}), "\n";
	} else {
		if (!defined($data->[0]{language}) || ref($data->[0]{language})) {
			say_msg("Invalid response from translation service.");
			exit 1;
		}
		print "$data->[0]{language}\n";
	}
}
exit 0;

sub lang_list {
# Display the list of supported languages, we can translate between any two of these languages #
	$url = "https://" . $host;
	$ua  = LWP::UserAgent->new(ssl_opts => {verify_hostname => 1});
	$ua->env_proxy;
	$ua->timeout($timeout);
	my $request = HTTP::Request->new('GET' => "$url/languages?api-version=3.0&scope=translation");
	my $response = $ua->request($request);
	if ($response->is_success) {
		my $data = decode_json($response->content);
		print "Supported languages list:\n",
			join("\n", sort keys %{$data->{translation}}), "\n";
	} else {
		say_msg("Failed to fetch language list.");
	}
	exit 1;
}

sub say_msg {
# Print messages to user if 'quiet' flag is not set #
	my @message = @_;
	warn @message if (!defined $options{q});
	return;
}

sub VERSION_MESSAGE {
# Help message #
	print "Text translation using Azure AI Translator API.\n\n",
		"Create an Azure AI Translator resource and set\n",
		"MSTRANSLATE_SUBSCRIPTION_KEY in the environment. For regional resources,\n",
		"also set MSTRANSLATE_SUBSCRIPTION_REGION.\n",
		"https://learn.microsoft.com/azure/ai-services/translator/\n\n",
		 "Supported options:\n",
		 " -t <text>      text string for translation\n",
		 " -f <file>      text file to translate\n",
		 " -l <lang>      specify the input language (optional)\n",
		 " -o <lang>      specify the output language\n",
		 " -q             quiet (Don't print any messages or warnings)\n",
		 " -e             deprecated; TLS is always used\n",
		 " -h             this help message\n",
		 " -v             supported languages list\n\n",
		 "Examples:\n",
		 "$0 -o fr -t \"Hello world\"\n\tTranslate \"Hello world\" in French.\n",
		 "$0 -t \"Salut tout le monde\"\n\tDetect the language of the text string.\n\n";
	exit 1;
}
