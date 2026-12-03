# This class provides the capability to manage non-Puppet PKI keys that are
# hosted on the Puppet server.
#
# The keydist directory must have the following structure:
#
# * ``${codedir}/${environment}/modules/#{module_name}/files/keydist/``
#     * ``cacerts``
#         * Any X.509 PEM formatted CA certificates that you want to serve to
#           your clients.
#     * ``<fqdn>``
#         * ``cacerts``
#             * Any X.509 PEM formatted CA certificates that you want to serve
#               to this particular client.
#         * ``<fqdn>.pem`` -> Host Private Key
#         * ``<fqdn>.pub`` -> Host Public Key
#
# If $pki is set to 'simp', the keydist directory will have the same structure,
# however it will be located in a separate module path so keys don't get clobbered
# when using r10k:
# * ``/var/simp/environments/${environment}/site_files/pki_files/files/keydist``
#
# @param pki
#   * If 'simp', certs will be copied from ``puppet:///modules/pki_files/keydist``
#
#   * If true or false, certs will be copied from ``puppet:///modules/${module_name}/keydist``
#
# @param base
#   The  directory to which certs will be copied.
#
# @param certname
#   The name of the cert to be used on this host
#
#   Defaults to the Puppet certname.
#
# @param private_key_source
#   The source of the private key content
#
#   * This parameter accepts the same values as the ``file`` type's ``source``
#     parameter
#
# @param public_key_source
#   The source of the private key content
#
#   * This parameter accepts the same values as the ``file`` type's ``source``
#     parameter
#
# @param auditd
#   Whether or not to enable auditing of the system keys
#
# @param sync_purge
#   Whether or not the PKI sync type should purge the destination directory
#
#   * If set to ``true`` (the default), the ``/etc/pki/cacerts`` directory
#     will have any non-recognized certificates removed.
#
# @param purge_key_dirs
#   Remove every file and directory in ``${base}/private`` and
#   ``${base}/public`` other than this host's key pair, such as keys left
#   behind after the host's ``certname`` changed
#
#   * **WARNING:** This is destructive. It also deletes any key material an
#     administrator placed in these directories by hand. Removed files are not
#     backed up to a filebucket.
#   * The purge runs only after both keys were retrieved in the same run. If
#     either key can't be retrieved, nothing is purged.
#   * When ``certname`` differs from the host's FQDN, the FQDN-named key pair
#     is kept too, because other modules read keys named after the FQDN by
#     default.
#   * ``pki::copy`` resources that copy ``$base`` purge their ``private`` and
#     ``public`` copies to match.
#   * Off by default, and it has never been on by default, so a
#     ``simp:defaults`` compliance profile must not enable it.
#
# @param cacerts_sources
#   Modulepath to look in for the CA certs. Normally this is a special
#   modulepath outside of the normal $codedir. The full path can be found
#   in the ``environment.conf`` or through ``puppet config print modulepath``
#
# @author https://github.com/simp/pupmod-simp-pki/graphs/contributors
#
class pki (
  Variant[Boolean,Enum['simp']] $pki                = simplib::lookup('simp_options::pki', { 'default_value' => 'simp' }),
  Stdlib::Absolutepath          $base               = simplib::lookup('simp_options::pki::source', { 'default_value' => '/etc/pki/simp/x509' }),
  String                        $certname           = pick($trusted['certname'], $facts['networking']['fqdn']),
  String                        $private_key_source = "puppet:///modules/${module_name}/keydist/${certname}/${certname}.pem",
  String                        $public_key_source  = "puppet:///modules/${module_name}/keydist/${certname}/${certname}.pub",
  Boolean                       $auditd             = simplib::lookup('simp_options::auditd', { 'default_value' => false }),
  Boolean                       $sync_purge         = true,
  Boolean                       $purge_key_dirs     = false,
  Array[String]                 $cacerts_sources    = [
    "puppet:///modules/${module_name}/keydist/cacerts",
    "puppet:///modules/${module_name}/keydist/cacerts/${certname}/cacerts",
  ]
) {
  if $pki == 'simp' {
    $_private_key_source = "puppet:///modules/pki_files/keydist/${certname}/${certname}.pem"
    $_public_key_source  = "puppet:///modules/pki_files/keydist/${certname}/${certname}.pub"
    $_cacerts_sources    = [
      'puppet:///modules/pki_files/keydist/cacerts',
      "puppet:///modules/pki_files/keydist/cacerts/${certname}/cacerts",
    ]
  }
  else {
    $_private_key_source = $private_key_source
    $_public_key_source  = $public_key_source
    $_cacerts_sources    = $cacerts_sources
  }

  # These are for reference by other modules and provide a consistent interface
  # for future updates.
  $private_key_dir     = "${base}/private"
  $public_key_dir      = "${base}/public"
  $private_key         = "${private_key_dir}/${certname}.pem"
  $public_key          = "${public_key_dir}/${certname}.pub"
  $cacerts             = "${base}/cacerts"
  $cacertfile          = "${base}/cacerts/cacerts.pem"
  $cacert_no_hdrs_file = "${base}/cacerts/cacerts_no_headers.pem"

  if $auditd {
    simplib::assert_optional_dependency($module_name, 'simp/auditd')

    include 'auditd'

    # Add audit rules for PKI key material
    auditd::rule { 'pki':
      content => "-w ${base} -p wa -k PKI",
    }
  }

  $_base_parent = dirname($base)
  file { $_base_parent:
    ensure => 'directory',
  }

  file { $base:
    ensure  => 'directory',
    owner   => 'root',
    group   => 'root',
    mode    => '0655',
    tag     => 'firstrun',
    require => File[$_base_parent],
  }

  file { $private_key_dir:
    ensure => 'directory',
    owner  => 'root',
    group  => 'root',
    mode   => '0550',
    tag    => 'firstrun',
  }

  file { $public_key_dir:
    ensure => 'directory',
    owner  => 'root',
    group  => 'root',
    mode   => '0555',
    tag    => 'firstrun',
  }

  file { $private_key:
    owner     => 'root',
    group     => 'root',
    mode      => '0440',
    source    => $_private_key_source,
    tag       => 'firstrun',
    seltype   => 'cert_t',
    show_diff => false,
  }

  file { $public_key:
    owner     => 'root',
    group     => 'root',
    mode      => '0444',
    source    => $_public_key_source,
    tag       => 'firstrun',
    seltype   => 'cert_t',
    show_diff => false,
  }

  if $purge_key_dirs {
    # Keep this host's key pair. When the certname isn't the FQDN, also keep
    # the FQDN-named pair, which other modules read by default.
    $_fqdn = $facts.dig('networking', 'fqdn')
    $_key_names = ($_fqdn =~ String[1] and $_fqdn != $certname) ? {
      true    => [$certname, $_fqdn],
      default => [$certname],
    }

    $_key_dirs = {
      $private_key_dir => 'pem',
      $public_key_dir  => 'pub',
    }

    $_key_dirs.each |$dir, $ext| {
      # find's -name takes a glob, so escape any glob characters in the names
      $_keep = $_key_names.map |$key_name| {
        ['!', '-name', regsubst("${key_name}.${ext}", '([\\\\*?\[])', '\\\\\1', 'G')]
      }
      $_find = ['/usr/bin/find', $dir, '-mindepth', '1', '-maxdepth', '1'] + flatten($_keep)

      # Requiring both keys means the purge is skipped when either key can't
      # be retrieved, so the host is never left without a key.
      exec { "pki purge ${dir}":
        command => $_find + ['-exec', '/usr/bin/rm', '-rf', '--', '{}', '+'],
        # find exits non-zero when its -exec command fails, so this succeeds
        # only when there is nothing to remove
        unless  => [$_find + ['-exec', '/usr/bin/false', '{}', '+']],
        require => File[$private_key, $public_key],
      }
    }
  }

  # This is a temporary holding space for certs coming from the Puppet server.
  # The pki_cert_sync type will take care of placing them appropriately.
  $ingress = "${base}/.cacerts_ingress"

  file { $ingress:
    ensure       => 'directory',
    owner        => 'root',
    group        => 'root',
    recurse      => true,
    mode         => '0644',
    purge        => true,
    force        => true,
    seltype      => 'cert_t',
    source       => $_cacerts_sources,
    sourceselect => 'all',
    tag          => 'firstrun',
    show_diff    => false,
  }

  file { $cacerts:
    ensure  => 'directory',
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    seltype => 'cert_t',
    recurse => true,
    tag     => 'firstrun',
  }

  pki_cert_sync { $cacerts:
    source => $ingress,
    tag    => 'firstrun',
    purge  => $sync_purge,
  }
}
