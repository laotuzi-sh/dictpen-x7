#include <linux/module.h>
#include <linux/fs.h>
#include <linux/mm.h>

#define P(t, f) printk(KERN_ERR "SBP %s.%s=%zu\n", #t, #f, offsetof(struct t, f))

static int __init sbp_init(void)
{
	printk(KERN_ERR "SBP BEGIN\n");
	printk(KERN_ERR "SBP sizeof(super_block)=%zu\n", sizeof(struct super_block));
	printk(KERN_ERR "SBP sizeof(address_space)=%zu\n", sizeof(struct address_space));
	printk(KERN_ERR "SBP sizeof(dentry)=%zu\n", sizeof(struct dentry));
	P(super_block, s_type);
	P(super_block, s_flags);
	P(super_block, s_instances);
	P(super_block, s_fs_info);
	P(super_block, s_id);
	P(super_block, s_root);
	P(super_block, s_inodes);
	P(super_block, s_dentry_lru);
	P(super_block, s_op);
	P(super_block, s_qcop);
	printk(KERN_ERR "SBP END\n");
	return -EINVAL;
}
module_init(sbp_init);
MODULE_LICENSE("GPL");
