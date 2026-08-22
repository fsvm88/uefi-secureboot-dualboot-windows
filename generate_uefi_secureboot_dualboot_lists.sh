#!/bin/bash

# AS DOCUMENTED AT
# https://wiki.gentoo.org/wiki/User:Sakaki/Sakaki%27s_EFI_Install_Guide/Configuring_Secure_Boot

# CHANGE ME: identify the CN (Common Name) used for your Secure Boot keys.
# This is embedded in the generated certificates and is only used to tell
# your keys apart in tools like `efi-readvar` / `KeyTool` - it can be
# anything you like (e.g. your name, hostname, or a label).
KEY_OWNER="${KEY_OWNER:-<your name>}"

BASEFOLDER=/etc/efikeys
mkdir -p "$BASEFOLDER/for_bios"
pushd "$BASEFOLDER" || exit 3

function readevar() {
	[[ $# -lt 1 ]] && die "readevar: no var supplied [PK,KEK,db,dbx]"
	local -r store_type="$1"
	if [ ! -f "old_${store_type}.esl" ]; then
		efi-readvar -v "${store_type}" -o "old_${store_type}.esl"
	else
		echo "WARNING: not overwriting file: old_${store_type}.esl"
	fi
}

function genkeys() {
	[[ $# -lt 2 ]] && die "genkeys [PK,KEK,db] \"key CN\""
	local -r key_type="$1"
	local -r key_cn="$2"
	if [ ! -f "${key_type}.key" ] && [ ! -f "${key_type}.crt" ]; then
		openssl req -new -x509 -newkey rsa:4096 -subj "/CN=${key_cn}/" -keyout "${key_type}.key" -out "${key_type}.crt" -days 3650 -nodes -sha256
		openssl x509 -outform DER -in "${key_type}.crt" -out "${key_type}.cert"
	else
		echo "WARNING: $key_type.key and/or $key_type.crt already exist, not overwriting"
	fi
}

function genlists() {
	[[ $# -lt 2 ]] && die "genlists [PK,KEK,db,old_dbx] [PK,KEK]"
	local -r list_type="$1"
	local -r signing_key="$2"
	local extra_args=""
	case "${list_type}" in
		"KEK"|"db") extra_args="-a";;
		*);;
	esac
	
	case "${list_type}" in
		"old_dbx")
			sign-efi-sig-list -k "${signing_key}.key" -c "${signing_key}.crt" "${list_type}" "${list_type}.esl" "${list_type}.auth"
			;;
		*)
			if [ ! -f "${list_type}.esl" ] && [ ! -f "${list_type}.auth" ]; then
				cert-to-efi-sig-list -g "$(uuidgen)" "${list_type}.crt" "${list_type}.esl"
				sign-efi-sig-list $extra_args -k "${signing_key}.key" -c "${signing_key}.crt" "${list_type}" "${list_type}.esl" "${list_type}.auth"
			else
				echo "WARNING: $list_type.esl and/or $list_type.auth already exist, not overwriting"
			fi
			;;
	esac
}

########### Read current store
# If files already exist they are not overwritten,
# because these should be the default BIOS ones
for x in PK KEK db dbx; do
	readevar "$x"
done

########### Generate new keys
genkeys PK "${KEY_OWNER}'s platform key"
genkeys KEK "${KEY_OWNER}'s key-exchange-key"
genkeys db "${KEY_OWNER}'s kernel-signing key"
chmod -v 0400 ./*.key


########### Generate new store lists and their signing
genlists PK PK
genlists KEK PK
genlists db KEK
genlists old_dbx KEK

########### Generate compound lists for KEK and DB, and sign them
cat old_KEK.esl KEK.esl > compound_KEK.esl
sign-efi-sig-list -k PK.key -c PK.crt KEK compound_KEK.esl compound_KEK.auth

cat old_db.esl db.esl > compound_db.esl
sign-efi-sig-list -k KEK.key -c KEK.crt db compound_db.esl compound_db.auth


########### FINAL COPY to make it easier to use: copy all required files to "for_bios" subfolder
# KEK
cp compound_KEK.esl for_bios/3_KEK.esl
cp compound_KEK.auth for_bios/3_KEK.auth
# db
cp compound_db.esl for_bios/2_db.esl
cp compound_db.auth for_bios/2_db.auth
# dbx
cp old_dbx.esl for_bios/1_dbx.esl
cp old_dbx.auth for_bios/1_dbx.auth
# PK
cp PK.esl for_bios/4_PK.esl
cp PK.auth for_bios/4_PK.auth
